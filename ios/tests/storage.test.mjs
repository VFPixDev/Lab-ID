import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {runInNewContext} from 'node:vm';
const storageScript=readFileSync(new URL('../Resources/native-storage.js',import.meta.url),'utf8');
const bridgeScript=readFileSync(new URL('../Resources/native-bridge.js',import.meta.url),'utf8');
function host(seed={},previous={}){
 class Storage {constructor(data={}){this.map=new Map(Object.entries(data));}setItem(k,v){this.map.set(String(k),String(v));}getItem(k){return this.map.get(String(k))??null;}removeItem(k){this.map.delete(String(k));}clear(){this.map.clear();}}
 const native=[],local=new Storage(previous),session=new Storage(),events={};
 const window={localStorage:local,__labStorageSeed:seed,__labPageNonce:'00000000-0000-4000-8000-000000000111',fetch:async()=>new Response('direct'),XMLHttpRequest:class{},WebApp:{receiveEvent(){}},addEventListener:(n,f)=>events[n]=f,webkit:{messageHandlers:{lab:{postMessage:m=>native.push(m)}}}};
 const context={window,crypto:globalThis.crypto,location:{href:'https://digital-id.max.ru/'},URL,Response,Request,Event,EventTarget,TextEncoder,setTimeout,clearTimeout,console:{}};
 runInNewContext(storageScript,context);runInNewContext(bridgeScript,context);
 const reply=(message,error=null)=>window.__labReply(message.id,{},error,message.page);
 return {window,local,session,native,events,reply,settle:()=>Promise.all(native.map(async m=>reply(m)))};
}
test('SDK snapshot, onboarding and photo are restored before app code without sending seed values back',()=>{
 const snapshot=JSON.stringify({data:{profileLevel:'lite',doneDocuments:['passport']},timestamp:1700000000000});
 const photo=JSON.stringify({data:'data:image/png;base64,c3ludGhldGlj',timestamp:1700000000000});
 const h=host({'snapshot::digitalId':snapshot,'photo::digitalId':photo,'onboarding_finished::digitalId':JSON.stringify({data:true,timestamp:1700000000000})});
 assert.equal(h.local.getItem('snapshot::digitalId'),snapshot);assert.equal(h.local.getItem('photo::digitalId'),photo);assert.equal(h.native.length,0);assert.equal(h.window.__labStorageSeed,undefined);assert.equal(h.window.__labPageNonce,undefined);
});
test('a new account seed removes previous tracked identity data, while unrelated ephemeral keys are not exported',()=>{
 const h=host({}, {'photo::digitalId':'old-private-photo','snapshot::digitalId':'old-profile','WebAppData':'not-persisted'});
 assert.equal(h.local.getItem('photo::digitalId'),null);assert.equal(h.local.getItem('snapshot::digitalId'),null);assert.equal(h.local.getItem('WebAppData'),'not-persisted');assert.equal(h.native.length,0);
});
test('only local allowlisted ID keys are persisted, with the native launch nonce',async()=>{
 const h=host();h.local.setItem('snapshot::digitalId','{"data":{"profileLevel":"lite"},"timestamp":1700000000000}');
 h.local.setItem('WebAppData','synthetic-no-export');h.local.setItem('__proto__','no-export');h.session.setItem('photo::digitalId','session-only');
 assert.equal(h.native.length,1);const message=h.native[0];assert.equal(message.action,'localStorage');assert.equal(message.page,'00000000-0000-4000-8000-000000000111');assert.equal(message.args.key,'snapshot::digitalId');h.reply(message);await h.window.__labFlushStorage();
});
test('remove and clear persist deletion without touching secure storage or arbitrary browser keys',async()=>{
 const h=host({'photo::digitalId':'synthetic'});h.local.removeItem('photo::digitalId');assert.equal(h.native[0].args.value,null);h.reply(h.native[0]);await h.window.__labFlushStorage();
 const before=h.native.length;h.local.clear();assert.ok(h.native.length>before);for(const m of h.native.slice(before)){assert.equal(m.action,'localStorage');assert.equal(m.args.value,null);assert.notEqual(m.args.key,'pin_salt::digitalId');h.reply(m);}await h.window.__labFlushStorage();
});
test('temporary persistence failure can be retried by flush using the newest value',async()=>{
 const h=host();h.local.setItem('photo::digitalId','first');h.reply(h.native[0],'storage_failed');await new Promise(r=>setImmediate(r));assert.equal(h.window.__labStorageFailed,true);
 h.local.setItem('photo::digitalId','newest');h.reply(h.native[1]);await h.window.__labFlushStorage();assert.equal(h.window.__labStorageFailed,false);assert.equal(h.local.getItem('photo::digitalId'),'newest');
 h.local.setItem('snapshot::digitalId','snapshot');h.reply(h.native[2],'storage_failed');await new Promise(r=>setImmediate(r));const flush=h.window.__labFlushStorage();await new Promise(r=>setImmediate(r));assert.equal(h.native[3].args.key,'snapshot::digitalId');h.reply(h.native[3]);await flush;assert.equal(h.window.__labStorageFailed,false);
});
test('a persisted original profile snapshot survives a fresh page and prevents the first-setup condition',async()=>{
 const first=host(),snapshot=JSON.stringify({data:{profileLevel:'lite',doneDocuments:['passport']},timestamp:1700000000000});
 first.local.setItem('snapshot::digitalId',snapshot);first.local.setItem('onboarding_finished::digitalId',JSON.stringify({data:true,timestamp:1700000000000}));
 const persisted={};for(const message of first.native){persisted[message.args.key]=message.args.value;first.reply(message);}await first.window.__labFlushStorage();
 const restarted=host(JSON.parse(JSON.stringify(persisted)));const stored=JSON.parse(restarted.local.getItem('snapshot::digitalId')).data;
 assert.equal(stored.profileLevel,'lite');assert.equal(!stored||stored.profileLevel==='empty',false);assert.equal(JSON.parse(restarted.local.getItem('onboarding_finished::digitalId')).data,true);assert.equal(restarted.native.length,0);
});
test('a late failed acknowledgement cannot replace the latest successful value or mark it unsaved',async()=>{
 const h=host();h.local.setItem('photo::digitalId','first');h.local.setItem('photo::digitalId','second');h.reply(h.native[1]);h.reply(h.native[0],'storage_failed');await h.window.__labFlushStorage();assert.equal(h.window.__labStorageFailed,false);assert.equal(h.local.getItem('photo::digitalId'),'second');
});
