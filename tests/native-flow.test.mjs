import {test} from 'node:test';
import assert from 'node:assert/strict';
import {NativePairing,startNativePhoto,cancelNativePhoto,consumeNativeCallback,nativeCallbackUrl} from '../src/native-flow.mjs';
function session(){return {id:'synthetic-session',record:{token:'synthetic-max',deviceId:'synthetic-device',expiresAt:1e15,storage:{}},audit:{log(){}},connection:{async connect(){},async request(op,body){assert.equal(op,105);assert.match(body.url,/^https:\/\/max.ru\//);return {botId:8250447,startParam:'ERROR_PHONE_MISMATCH'};},async launch(){return new URL('https://digital-id.max.ru/#WebAppData=start_param%3DERROR_PHONE_MISMATCH');}}};}
const callback='max://max.ru/:current?externalCallback=1&type=4&code=synthetic-code&state=synthetic-photo-state';
test('native pairing is bounded, one-use, expires, binds MAX token/device, preserves the original record',()=>{
  let now=1000;const pairs=new NativePairing({now:()=>now}),s=session(),before=JSON.stringify(s.record);
  const ticket=pairs.start(s).link.split('#')[1];assert.equal(pairs.finish(ticket),s);assert.equal(JSON.stringify(s.record),before);assert.throws(()=>pairs.finish(ticket),/native_pair_expired/);
  const expired=pairs.start(s).link.split('#')[1];now+=300001;assert.throws(()=>pairs.finish(expired),/native_pair_expired/);
  const stale=pairs.start(s).link.split('#')[1];s.record.token='changed';assert.throws(()=>pairs.finish(stale),/native_pair_expired/);
  const moved=pairs.start(s).link.split('#')[1];s.record.deviceId='different';assert.throws(()=>pairs.finish(moved),/native_pair_expired/);
  const closed=pairs.start(s).link.split('#')[1];s.closed=true;assert.throws(()=>pairs.finish(closed),/native_pair_expired/);
  assert.throws(()=>pairs.start(s),/login_required/);
});
test('standalone pairing exports only the chosen MAX binding, never the vault ID/access/passkey/ID token/callback',()=>{
  const pairs=new NativePairing(),s=session();s.record.biometry={token:'synthetic-protected-id',credential:{id:'synthetic-passkey'}};s.record.esiaState='synthetic-oauth';s.record.guError='synthetic-error';
  const before=JSON.stringify(s.record),ticket=pairs.start(s).link.split('#')[1],exported=pairs.export(ticket);
  assert.equal(exported.token,s.record.token);assert.equal(exported.deviceId,s.record.deviceId);assert.deepEqual(Object.keys(exported).sort(),['deviceId','osVersion','storage','token','userAgent','version']);assert.equal(JSON.stringify(exported).includes('synthetic-protected-id'),false);assert.equal(JSON.stringify(exported).includes('synthetic-passkey'),false);assert.equal(JSON.stringify(exported).includes('synthetic-oauth'),false);assert.equal(JSON.stringify(s.record),before);exported.storage.x='changed';assert.equal(s.record.storage.x,undefined);assert.throws(()=>pairs.export(ticket),/native_pair_expired/);
});
test('native callback only normalizes the exact known MAX code route and rejects unrelated schemes/types/credentials/fragments',()=>{
  assert.equal(nativeCallbackUrl(callback),callback.replace('max:','https:'));
  for(const link of [callback.replace('max.ru','evil.test'),callback.replace('max:','http:'),callback.replace('type=4','type=5'),callback.replace('/:current','/chat'),callback+'#private',callback.replace('max.ru','name:password@max.ru'),callback.replace('max.ru','max.ru:8080')])assert.throws(()=>nativeCallbackUrl(link));
});
test('photo needs an explicitly armed live permission; returned error is checked and accepted code is never replayed',async()=>{
  const s=session(),before=JSON.stringify(s.record);
  await assert.rejects(()=>consumeNativeCallback(s,callback,async()=>{}),/native_photo_not_started/);
  startNativePhoto(s);let saves=0;const result=await consumeNativeCallback(s,callback,async()=>saves++);
  assert.equal(result.error,'ERROR_PHONE_MISMATCH');assert.equal(saves,1);assert.equal(s.nativePhoto,undefined);assert.equal(s.record.token,'synthetic-max');assert.equal(s.record.deviceId,'synthetic-device');assert.equal(s.record.storage instanceof Object,true);
  await assert.rejects(()=>consumeNativeCallback(s,callback,async()=>{}),/native_photo_not_started/);
  delete s.record.guError;assert.equal(JSON.stringify(s.record),before);
});
test('a document state mismatch NEVER falls back to the photo permission; errors/expiry/revocation fail closed',async()=>{
  const s=session();s.record.esiaState='synthetic-doc-state';s.record.esiaExpiresAt=Date.now()+10000;startNativePhoto(s);
  await assert.rejects(()=>consumeNativeCallback(s,callback,async()=>{}),/callback_state_mismatch/);assert.ok(s.nativePhoto);delete s.record.esiaState;
  startNativePhoto(s,{now:()=>1000});await assert.rejects(()=>consumeNativeCallback(s,callback,async()=>{},{now:()=>1201001}),/native_photo_not_started/);
  startNativePhoto(s);s.record.token='revoked';await assert.rejects(()=>consumeNativeCallback(s,callback,async()=>{}),/native_photo_not_started/);
  startNativePhoto(s);s.connection.request=async()=>{throw Error('max_disconnected');};await assert.rejects(()=>consumeNativeCallback(s,callback,async()=>{}),/max_disconnected/);assert.equal(s.nativePhoto,undefined);assert.equal(s.record.token,'revoked');
});

test('cancelling and restarting a native photo cannot race an in-flight callback',async()=>{
  const s=session();startNativePhoto(s);let release;
  s.connection.connect=()=>new Promise(resolve=>release=resolve);
  const running=consumeNativeCallback(s,callback,async()=>{});
  await assert.rejects(()=>cancelNativePhoto(s),/operation_busy/);assert.throws(()=>startNativePhoto(s),/operation_busy/);
  release();await running;startNativePhoto(s);await cancelNativePhoto(s);assert.equal(s.nativePhoto,undefined);
});

test('native photo permission must still be valid after connecting',async()=>{
  const s=session();
  let now=1000,submitted=false;
  startNativePhoto(s,{now:()=>now});
  s.connection.connect=async()=>{now+=20*60*1000;};
  s.connection.request=async()=>{submitted=true;};
  await assert.rejects(consumeNativeCallback(s,callback,async()=>{},{now:()=>now}),/native_photo_not_started/);
  assert.equal(submitted,false);
});
