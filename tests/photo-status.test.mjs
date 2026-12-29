import {test} from 'node:test';
import assert from 'node:assert/strict';
import {checkPhotoStatus} from '../src/photo-status.mjs';
import {summarize} from '../src/audit.mjs';
function session(){return {record:{token:'synthetic-login',deviceId:'synthetic-device',storage:{device:{}}},audit:{log(){}},connection:{async launch(){return new URL('https://digital-id.max.ru/#WebAppData=synthetic-signed-data');}}};}
test('photo probe uses fresh signed launch and device, never upgrades or returns photo/credentials',async()=>{
  const s=session(),before=JSON.stringify(s.record),seen=[];
  for(const status of ['lite_valid','photo_created','device_mismatch','invalid','valid','not_found']){
    const result=await checkPhotoStatus(s,{fetchImpl:async(url,options)=>{seen.push({url,options});return new Response(JSON.stringify({status,photo:'synthetic-private-photo'}));}});
    assert.equal(result.status,status);assert.equal(result.photoAvailable,status==='photo_created');assert.equal(JSON.stringify(result).includes('synthetic'),false);
  }
  assert.equal(JSON.stringify(s.record),before);
  for(const {url,options}of seen){assert.equal(url,'https://ext-api.max.ru/digital-id-verify-photo');assert.deepEqual(JSON.parse(options.body),{device_id:'synthetic-device'});assert.equal(options.headers.Authorization,'#WebAppData=synthetic-signed-data');assert.equal(options.redirect,'manual');}
});
test('failed/unrecognized/photo-less checks never declare photo available; probes serialize and preserve records',async()=>{
  const s=session();assert.equal((await checkPhotoStatus(s,{fetchImpl:async()=>new Response('{"status":"photo_created"}')})).photoAvailable,false);
  await assert.rejects(()=>checkPhotoStatus(s,{fetchImpl:async()=>new Response('{"status":"failed"}')}),/invalid_upstream_response/);
  await assert.rejects(()=>checkPhotoStatus(s,{fetchImpl:async()=>new Response('{"status":"valid"}',{status:500})}),/photo_check_failed/);
  await assert.rejects(()=>checkPhotoStatus(s,{fetchImpl:async()=>new Response('',{status:302})}),/upstream_redirect_denied/);
  let release;const waiting=new Promise(r=>release=r),first=checkPhotoStatus(s,{fetchImpl:async()=>{await waiting;return new Response('{"status":"lite_valid"}');}});
  await assert.rejects(()=>checkPhotoStatus(s),/operation_busy/);release();await first;assert.equal(s.photoBusy,undefined);
  const log=JSON.stringify(summarize({status:'lite_valid',hasPhoto:false,payload:{photo:'synthetic-private-photo',device_id:'synthetic-private-device'}}));assert.match(log,/lite_valid/);assert.equal(log.includes('synthetic'),false);
});
