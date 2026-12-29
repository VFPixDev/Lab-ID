import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createHash,generateKeyPairSync,randomBytes,sign} from 'node:crypto';
import {encodeCBOR} from '@levischuck/tiny-cbor';
import {WebAuthn} from '../src/webauthn.mjs';
const origin='http://localhost:8787',hash=b=>createHash('sha256').update(b).digest(),base=b=>Buffer.from(b).toString('base64url');
function authenticator(){
  const {publicKey,privateKey}=generateKeyPairSync('ec',{namedCurve:'prime256v1'}),jwk=publicKey.export({format:'jwk'}),id=randomBytes(32);
  const cose=Buffer.from(encodeCBOR(new Map([[1,2],[3,-7],[-1,1],[-2,new Uint8Array(Buffer.from(jwk.x,'base64url'))],[-3,new Uint8Array(Buffer.from(jwk.y,'base64url'))]])));
  const data=(flags,counter,rp='localhost')=>{const n=Buffer.alloc(4);n.writeUInt32BE(counter);return Buffer.concat([hash(rp),Buffer.from([flags]),n]);};
  return {
    register(challenge,{uv=true}={}){const len=Buffer.alloc(2);len.writeUInt16BE(id.length);const authData=Buffer.concat([data(uv?0x45:0x41,0),Buffer.alloc(16),len,id,cose]);return {id:base(id),rawId:base(id),type:'public-key',response:{clientDataJSON:base(JSON.stringify({type:'webauthn.create',challenge,origin,crossOrigin:false})),attestationObject:base(encodeCBOR(new Map([['fmt','none'],['attStmt',new Map()],['authData',new Uint8Array(authData)]]))),transports:['internal']},clientExtensionResults:{}};},
    assert(challenge,{counter=1,uv=true,rp='localhost',from=origin,corrupt=false}={}){const client=Buffer.from(JSON.stringify({type:'webauthn.get',challenge,origin:from,crossOrigin:false})),authData=data(uv?5:1,counter,rp),signature=sign('sha256',Buffer.concat([authData,hash(client)]),privateKey);if(corrupt)signature[signature.length-1]^=1;return {id:base(id),rawId:base(id),type:'public-key',response:{clientDataJSON:base(client),authenticatorData:base(authData),signature:base(signature),userHandle:null},clientExtensionResults:{}};}
  };
}
test('WebAuthn registers a verified credential and only releases/updates the token with a signed UV assertion',async()=>{
  const w=new WebAuthn(origin),s={record:{token:'synthetic-max-token',deviceId:'synthetic-device'}},a=authenticator();let saves=0;const save=async()=>{saves++;};
  const registration=await w.options(s,{operation:'register'});assert.equal(registration.options.authenticatorSelection.userVerification,'required');
  assert.equal((await w.verify(s,{response:a.register(registration.options.challenge)},save)).accessGranted,true);
  assert.equal(w.info(s,true).tokenSaved,false);
  w.lock(s); // Exercise the independent assertion path after the grant closes.
  const update=await w.options(s,{operation:'update',token:'synthetic-id-token'});await w.verify(s,{response:a.assert(update.options.challenge)},save);
  assert.equal(s.record.biometry.token,'synthetic-id-token');
  const persisted=JSON.parse(JSON.stringify(s.record)),restored={record:persisted},fresh=new WebAuthn(origin);
  const auth=await fresh.options(restored,{operation:'authenticate'}),response=a.assert(auth.options.challenge,{counter:2});assert.deepEqual(await fresh.verify(restored,{response},save),{token:'synthetic-id-token'});
  await assert.rejects(fresh.verify(restored,{response}),/challenge_expired/);assert.equal(saves,3);
  fresh.lock(restored);
  const removal=await fresh.options(restored,{operation:'update',token:''});await fresh.verify(restored,{response:a.assert(removal.options.challenge,{counter:3})},save);assert.equal(fresh.info(restored,true).tokenSaved,false);
});
test('WebAuthn rejects wrong challenge/origin/RP/signature, absent UV, stale counter and expired challenge',async()=>{
  let now=1000;const w=new WebAuthn(origin,{now:()=>now}),s={record:{token:'synthetic',deviceId:'synthetic-device'}},a=authenticator();
  let r=await w.options(s,{operation:'register'});await assert.rejects(w.verify(s,{response:a.register(r.options.challenge,{uv:false})}),/verification_failed/);assert.equal(s.record.biometry,undefined);
  r=await w.options(s,{operation:'register'});await w.verify(s,{response:a.register(r.options.challenge)});
  w.lock(s);
  r=await w.options(s,{operation:'update',token:'synthetic-id-token'});await w.verify(s,{response:a.assert(r.options.challenge,{counter:1})});
  for(const changes of [{uv:false},{from:'https://evil.test'},{rp:'evil.test'},{corrupt:true},{counter:1}]){
    const o=await w.options(s,{operation:'authenticate'});await assert.rejects(w.verify(s,{response:a.assert(o.options.challenge,{counter:2,...changes})}),/verification_failed/);assert.equal(s.record.biometry.credential.counter,1);
  }
  let o=await w.options(s,{operation:'authenticate'});await assert.rejects(w.verify(s,{response:a.assert('wrong-challenge',{counter:2})}),/verification_failed/);
  o=await w.options(s,{operation:'authenticate'});now+=120001;await assert.rejects(w.verify(s,{response:a.assert(o.options.challenge,{counter:2})}),/challenge_expired/);
  const other={record:{token:'synthetic',deviceId:'different-device'}};await assert.rejects(w.verify(other,{response:a.assert(o.options.challenge,{counter:2})}),/challenge_expired/);
});

test('one verified UV ceremony permits only bounded clear/replacement writes, never token reads',async()=>{
  let now=1000;const w=new WebAuthn(origin,{now:()=>now}),s={record:{token:'synthetic-max',deviceId:'synthetic-device'}},a=authenticator();let saved=0;
  const save=async()=>{saved++;};let options=await w.options(s,{operation:'register'});await w.verify(s,{response:a.register(options.options.challenge)},save);
  const legacy=await w.options(s,{operation:'update',token:'synthetic-legacy-token'});assert.ok(legacy.options);assert.equal(legacy.completed,undefined);assert.equal(s.record.biometry.token,undefined);
  const counter=s.record.biometry.credential.counter;
  let result=await w.options(s,{operation:'update',followup:true,token:null},save);assert.deepEqual(result,{operation:'update',completed:true,result:{status:'removed'}});
  result=await w.options(s,{operation:'update',followup:true,token:'synthetic-id-token'},save);assert.equal(result.completed,true);assert.equal(s.record.biometry.token,'synthetic-id-token');assert.equal(s.record.biometry.credential.counter,counter);assert.equal(saved,3);
  result=await w.options(s,{operation:'update',followup:true,token:'another-token'});assert.ok(result.options);assert.equal(s.record.biometry.token,'synthetic-id-token');
  await w.verify(s,{response:a.assert(result.options.challenge,{counter:1})},save);
  // A read after a write or another read always has a fresh server challenge.
  options=await w.options(s,{operation:'authenticate'});assert.ok(options.options);await w.verify(s,{response:a.assert(options.options.challenge,{counter:2})},save);
  options=await w.options(s,{operation:'authenticate'});assert.ok(options.options);await w.verify(s,{response:a.assert(options.options.challenge,{counter:3})},save);
  const expire=now+30000;now=expire;result=await w.options(s,{operation:'update',followup:true,token:null});assert.ok(result.options);assert.equal(s.record.biometry.token,'another-token');
});

test('follow-up grants fail closed on session/credential changes, replay, save failure and process restart',async()=>{
  for(const change of ['max','credential','counter','closed','clear_twice','save','restart']){
    const w=new WebAuthn(origin),s={record:{token:'synthetic-max',deviceId:'synthetic-device'}},a=authenticator();const registration=await w.options(s,{operation:'register'});await w.verify(s,{response:a.register(registration.options.challenge)});
    if(change==='max')s.record.token='new-max-session';if(change==='credential')s.record.biometry.credential.id='changed';if(change==='counter')s.record.biometry.credential.counter++;if(change==='closed'){
      s.closed=true;
      await assert.rejects(w.options(s,{operation:'update',followup:true,token:'synthetic-token'}),/login_required/);
      assert.equal(s.record.biometry.token,undefined);
      continue;
    }
    if(change==='save')await assert.rejects(w.options(s,{operation:'update',followup:true,token:'synthetic-token'},async()=>{throw Error('synthetic_save_failed');}),/save_failed/);
    if(change==='clear_twice'){await w.options(s,{operation:'update',followup:true,token:null});const repeated=await w.options(s,{operation:'update',followup:true,token:null});assert.ok(repeated.options);continue;}
    const handler=change==='restart'?new WebAuthn(origin):w,result=await handler.options(s,{operation:'update',followup:true,token:'synthetic-token'});
    assert.ok(result.options);assert.equal(result.completed,undefined);assert.equal(s.record.biometry.token,undefined);
  }
});

test('password-authorized replacement is atomic, retains the ID token, is one-use and expires',async()=>{
  let now=1000;const w=new WebAuthn(origin,{now:()=>now}),s={record:{token:'synthetic-max',deviceId:'stable-device'}},old=authenticator(),next=authenticator();
  let o=await w.options(s,{operation:'register'});await w.verify(s,{response:old.register(o.options.challenge)});
  await w.options(s,{operation:'update',followup:true,token:'synthetic-id'});const prior=JSON.stringify(s.record.biometry);
  await assert.rejects(w.options(s,{operation:'replace'}),/recovery_required/);
  w.allowReplacement(s);o=await w.options(s,{operation:'replace'});assert.equal(JSON.stringify(s.record.biometry),prior);
  await assert.rejects(w.verify(s,{response:next.register(o.options.challenge,{uv:false})}),/verification_failed/);assert.equal(JSON.stringify(s.record.biometry),prior);
  await assert.rejects(w.options(s,{operation:'replace'}),/recovery_required/);
  w.allowReplacement(s);o=await w.options(s,{operation:'replace'});await assert.rejects(w.verify(s,{response:next.register(o.options.challenge)},async()=>{throw Error('synthetic_disk_failed');}),/verification_failed/);assert.equal(JSON.stringify(s.record.biometry),prior);
  w.allowReplacement(s);now+=60001;await assert.rejects(w.options(s,{operation:'replace'}),/recovery_required/);
  w.allowReplacement(s);o=await w.options(s,{operation:'replace'});await w.verify(s,{response:next.register(o.options.challenge)});assert.notEqual(s.record.biometry.credential.id,JSON.parse(prior).credential.id);assert.equal(s.record.biometry.token,'synthetic-id');assert.equal(s.record.deviceId,'stable-device');assert.equal(s.record.token,'synthetic-max');
  await assert.rejects(w.remove(s,async()=>{throw Error('synthetic_save_failed');}),/save_failed/);assert.ok(s.record.biometry.credential);
  await w.remove(s,async()=>{});assert.equal(s.record.biometry,undefined);assert.equal(s.record.token,'synthetic-max');assert.equal(s.record.deviceId,'stable-device');
});

test('WebAuthn reserves the challenge generator and checks session identity before token release',async()=>{
  const w=new WebAuthn(origin),s={record:{token:'synthetic-max',deviceId:'stable-device'}},a=authenticator();
  const first=w.options(s,{operation:'register'});
  await assert.rejects(w.options(s,{operation:'register'}),/webauthn_busy/);
  const challenge=(await first).options.challenge;
  await w.verify(s,{response:a.register(challenge)});
  await w.options(s,{operation:'update',followup:true,token:'synthetic-id'});
  const request=await w.options(s,{operation:'authenticate'});
  s.record.deviceId='new-device';
  await assert.rejects(w.verify(s,{response:a.assert(request.options.challenge)}),/login_required/);
  assert.equal(s.record.biometry.credential.counter,0);
  s.record.deviceId='stable-device';
  const next=await w.options(s,{operation:'authenticate'});
  await assert.rejects(w.verify(s,{response:a.assert(next.options.challenge)},async()=>{s.closed=true;}),/webauthn_verification_failed/);
});

test('WebAuthn recovery must still be authorized at verification time',async()=>{
  let now=1000;
  const w=new WebAuthn(origin,{now:()=>now}),s={record:{token:'synthetic',deviceId:'stable-device'}},a=authenticator();
  const register=await w.options(s,{operation:'register'});
  await w.verify(s,{response:a.register(register.options.challenge)});
  const original=s.record.biometry.credential.id;
  w.allowReplacement(s);
  const replacement=await w.options(s,{operation:'replace'});
  now+=60000;
  await assert.rejects(w.verify(s,{response:authenticator().register(replacement.options.challenge)}),/challenge_expired/);
  assert.equal(s.record.biometry.credential.id,original);
});
