import {test} from 'node:test';
import assert from 'node:assert/strict';
import {mkdtemp,rm} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {RateLimiter,boundedBytes,loginQrLink,esiaStateFromReply,declaredOrigin,securityHeaders} from '../src/security.mjs';
import {consumeEsiaCallback,cancelEsiaWait} from '../src/esia-callback.mjs';
import {rotateAuthenticatedSession} from '../src/auth-session.mjs';
import {Vault} from '../src/vault.mjs';
import {summarize} from '../src/audit.mjs';

test('log allowlist rejects short authorization codes and untrusted nested metadata',()=>{
  const secrets=['private-secret','ABCDEF','WebAppPrivateSecret'];
  const output=JSON.stringify(summarize({payload:{code:secrets[0],error:secrets[1],event:secrets[2],opcode:12345678},code:'ERROR_PHONE_MISMATCH'}));
  for(const value of secrets)assert.equal(output.includes(value),false);assert.equal(output.includes('12345678'),false);assert.match(output,/ERROR_PHONE_MISMATCH/);
});

test('request budgets remain bounded and recover after expiry without accepting new live entries',()=>{
  let now=0;const limiter=new RateLimiter({now:()=>now,maxEntries:2});limiter.take('one',2,1000);limiter.take('one',2,1000);assert.throws(()=>limiter.take('one',2,1000),/rate_limited/);
  limiter.take('two',2,1000);assert.throws(()=>limiter.take('three',2,1000),/rate_limited/);now=1001;limiter.take('three',2,1000);assert.equal(limiter.buckets.size,1);
});

test('stream size is enforced before full response allocation, including chunked bodies',async()=>{
  let cancelled=false;const stream=new ReadableStream({start(c){c.enqueue(new Uint8Array(3));c.enqueue(new Uint8Array(3));},cancel(){cancelled=true;}});
  await assert.rejects(()=>boundedBytes(new Response(stream),4),/upstream_response_too_large/);assert.equal(cancelled,true);
  await assert.rejects(()=>boundedBytes(new Response('tiny',{headers:{'Content-Length':'999'}}),4),/upstream_response_too_large/);
  assert.equal((await boundedBytes(new Response('ok'),4)).toString(),'ok');
});

test('only the original HTTPS MAX authentication route can be offered for same-phone approval',()=>{
  assert.equal(loginQrLink('https://max.ru/:auth/synthetic?token=synthetic'),'https://max.ru/:auth/synthetic?token=synthetic');
  for(const url of ['https://max.ru/:current?code=synthetic','https://max.ru/chat','https://max.ru.evil.test/:auth','http://max.ru/:auth','https://user:password@max.ru/:auth','https://max.ru:9000/:auth','https://max.ru/:auth#secret'])assert.throws(()=>loginQrLink(url));
});

test('failed HTTP-200 ESIA responses cannot become a prepared state, and nonlocal plaintext origins are refused',()=>{
  assert.equal(esiaStateFromReply(true,{status:'failed',data:{state:'synthetic'}}),undefined);
  assert.equal(esiaStateFromReply(false,{status:'success',data:{state:'synthetic'}}),undefined);
  assert.equal(esiaStateFromReply(true,{status:'success',data:{state:'synthetic'}}),'synthetic');
  assert.equal(declaredOrigin('http://localhost:8787'),'http://localhost:8787');assert.equal(declaredOrigin('https://lab.example'),'https://lab.example');
  for(const url of ['http://lab.example','https://user:pass@lab.example','https://lab.example/path','https://lab.example/?code=secret'])assert.throws(()=>declaredOrigin(url));
  const headers=new Map(),res={setHeader:(k,v)=>headers.set(k,v)};securityHeaders(res,'https://lab.example');assert.match(headers.get('Content-Security-Policy'),/frame-ancestors 'none'/);assert.match(headers.get('Content-Security-Policy'),/nonce-/);assert.equal(headers.get('X-Frame-Options'),'DENY');assert.ok(headers.has('Strict-Transport-Security'));
});

test('ESIA callback is one-use, rejects concurrency/expiry and preserves a real business failure',async()=>{
  let unblock,calls=0;const waiting=new Promise(r=>unblock=r),s={record:{token:'synthetic',esiaState:'synthetic-state',esiaExpiresAt:2000},audit:{log(){}},connection:{async connect(){await waiting;},async request(){calls++;return {botId:8250447,startParam:'ERROR_PHONE_MISMATCH'};},async launch(){return new URL('https://digital-id.max.ru/#WebAppData=start_param%3DERROR_PHONE_MISMATCH');}}};
  const url='https://max.ru/:current?externalCallback=1&type=4&code=synthetic-code&state=synthetic-state';
  const first=consumeEsiaCallback(s,url,async()=>{},{now:()=>1000});await assert.rejects(()=>consumeEsiaCallback(s,url,async()=>{},{now:()=>1000}),/operation_busy/);unblock();
  assert.equal((await first).error,'ERROR_PHONE_MISMATCH');assert.equal(calls,1);assert.equal(s.record.esiaState,undefined);await assert.rejects(()=>consumeEsiaCallback(s,url,async()=>{},{now:()=>1000}),/callback_state_mismatch/);
  s.record.esiaState='synthetic-state';s.record.esiaExpiresAt=999;await assert.rejects(()=>consumeEsiaCallback(s,url,async()=>{},{now:()=>1000}),/callback_expired/);assert.equal(calls,1);
});

test('authentication rotates the cookie while preserving the encrypted device and invalidating the old record',async()=>{
  const dir=await mkdtemp(join(tmpdir(),'lab-id-rotate-'));try{
    const vault=new Vault(dir);await vault.init();const s={id:'synthetic-old',record:{deviceId:'synthetic-device',expiresAt:Date.now()+60000,auditId:'synthetic-audit',storage:{}},connection:{},audit:{log(){}}};await vault.save(s.id,s.record);
    const sessions=new Map([[s.id,s]]);let cookie;await rotateAuthenticatedSession(s,'synthetic-token',{vault,sessions,setCookie:(_,id)=>cookie=id,res:{}});
    assert.notEqual(cookie,'synthetic-old');assert.equal(s.id,cookie);assert.equal(s.record.deviceId,'synthetic-device');assert.equal((await vault.load(cookie)).token,'synthetic-token');assert.equal(await vault.load('synthetic-old'),null);assert.equal(sessions.has('synthetic-old'),false);
  }finally{await rm(dir,{recursive:true,force:true});}
});

test('cancelling ESIA wait is local, serialized with callback and restores state on save failure',async()=>{
  const s={record:{token:'synthetic-max',esiaState:'synthetic-state',esiaExpiresAt:12345,deviceId:'stable'}};
  s.callbackBusy=true;await assert.rejects(cancelEsiaWait(s,async()=>{}),/operation_busy/);delete s.callbackBusy;
  await assert.rejects(cancelEsiaWait(s,async()=>{throw Error('synthetic_disk_failed');}),/disk_failed/);assert.equal(s.record.esiaState,'synthetic-state');assert.equal(s.record.esiaExpiresAt,12345);
  await cancelEsiaWait(s,async()=>{});assert.equal(s.record.esiaState,undefined);assert.equal(s.record.esiaExpiresAt,undefined);assert.equal(s.record.token,'synthetic-max');assert.equal(s.record.deviceId,'stable');
});

test('ESIA state is consumed durably before dispatch, including a lost or malformed reply',async()=>{
  const url='https://max.ru/:current?externalCallback=1&type=4&code=synthetic-code&state=synthetic-state';
  for(const kind of ['disk','lost','missing','closed','expired']){
    const events=[];let now=1000;
    const s={record:{token:'synthetic',esiaState:'synthetic-state',esiaExpiresAt:2000},connection:{
      async connect(){if(kind==='closed')s.closed=true;if(kind==='expired')now=2000;},
      async request(){events.push('dispatch');if(kind==='lost')throw Error('max_disconnected');return {};}
    }};
    const save=async()=>{
      assert.equal(s.record.esiaState,undefined);
      events.push('save');
      if(kind==='disk')throw Error('save_failed');
    };
    const process=()=>consumeEsiaCallback(s,url,save,{now:()=>now});
    const errors={disk:/save_failed/,lost:/max_disconnected/,missing:/missing_callback_launch/,closed:/login_required/,expired:/callback_expired/};
    await assert.rejects(process(),errors[kind]);
    if(kind==='lost'||kind==='missing'){
      await assert.rejects(process(),/callback_state_mismatch/);
      assert.deepEqual(events,['save','dispatch']);
    }else{
      assert.deepEqual(events,kind==='disk'?['save']:[]);
      assert.equal(s.record.esiaState,'synthetic-state');
    }
  }
});
