import {test} from 'node:test';import assert from 'node:assert/strict';import {readFileSync} from 'node:fs';import {runInNewContext} from 'node:vm';
const script=readFileSync(new URL('../Resources/native-bridge.js',import.meta.url),'utf8');
function host(extra={}){const native=[],direct=[],replies=[],lifecycle={};const window={fetch:async(...args)=>{direct.push(args);return new Response('direct');},XMLHttpRequest:extra.NativeXHR||class{},WebApp:{receiveEvent:(...args)=>replies.push(args)},addEventListener:(event,fn)=>lifecycle[event]=fn,webkit:{messageHandlers:{lab:{postMessage:m=>native.push(m)}}}};runInNewContext(script,{crypto:globalThis.crypto,window,location:{href:'https://digital-id.max.ru/'},URL,Response,Request,Event,EventTarget,TextEncoder,AbortController,setTimeout,clearTimeout,console:{},...extra});return {window,native,direct,replies,lifecycle,respond:(body,status=200)=>{const m=native.at(-1);window.__labReply(m.id,{status,body},null,m.page);}};}
test('native fetch routes only fixed ID APIs and normalizes signed ESIA data without changing its query',async()=>{const h=host(),p=h.window.fetch('https://ext-api.max.ru/v3.1/digital-id/security-status');assert.equal(h.native[0].args.url,'https://ext-api.max.ru/v3.1/digital-id/security-status');h.respond('{"status":"success"}');assert.equal((await(await p).json()).status,'success');const query=h.window.fetch('https://ep.oneme.ru/api/esia/v1/status?sig=synthetic');assert.equal(h.native.at(-1).args.url,'https://ep.oneme.ru/api/esia/v2/status?sig=synthetic');h.respond('{"status":"failed"}');assert.equal((await(await query).json()).status,'failed');await h.window.fetch('https://evil.test/test');assert.equal(h.direct.length,1);});
test('original XHR receives JSON/status/loadend through the direct native transport',async()=>{const h=host(),xhr=new h.window.XMLHttpRequest();let loaded=0;xhr.onloadend=()=>loaded++;xhr.open('POST','https://ext-api.max.ru/digital-id-verify-photo');xhr.responseType='json';const pending=xhr.send('{"device_id":"synthetic"}');assert.equal(h.native[0].args.body,'{"device_id":"synthetic"}');h.respond('{"status":"lite_valid"}',200);await pending;assert.equal(xhr.readyState,4);assert.equal(xhr.response.status,'lite_valid');assert.equal(loaded,1);assert.equal(xhr.status,200);});
test('bridge never fabricates biometric success and pagehide rejects stale promises',async()=>{const h=host();h.window.WebViewHandler.postEvent('WebAppBiometryRequestAuth',JSON.stringify({requestId:'synthetic'}));assert.equal(h.replies.length,0);h.window.__labReply(h.native[0].id,{token:'synthetic-id-token'},null,h.native[0].page);await new Promise(r=>setImmediate(r));assert.equal(h.replies[0][1].token,'synthetic-id-token');const p=h.window.fetch('https://ext-api.max.ru/digital-id-verify-photo');h.lifecycle.pagehide();await assert.rejects(p,/page_closed/);});
test('empty ID response preserves HTTP 204 without fabricating a JSON body',async()=>{const h=host(),p=h.window.fetch('https://ext-api.max.ru/v3.1/digital-id/delete-profile',{method:'DELETE'});h.respond('',204);const r=await p;assert.equal(r.status,204);assert.equal(await r.text(),'');});
test('XHR JSON empty or malformed response stays a successful HTTP response with null JSON',async()=>{for(const body of ['', 'not-json']){const h=host(),xhr=new h.window.XMLHttpRequest();let loaded=0,errors=0;xhr.onload=()=>loaded++;xhr.onerror=()=>errors++;xhr.open('GET','https://ext-api.max.ru/v3/digital-id/config');xhr.responseType='json';const p=xhr.send();h.respond(body,body?200:204);await p;assert.equal(xhr.response,null);assert.equal(xhr.status,body?200:204);assert.equal(loaded,1);assert.equal(errors,0);}});
test('aborted XHR ignores its result and can be opened for a new request',async()=>{const h=host(),xhr=new h.window.XMLHttpRequest();let loaded=0;xhr.onload=()=>loaded++;xhr.open('GET','https://ext-api.max.ru/v3/digital-id/config');const cancelled=xhr.send();const old=h.native[0];xhr.abort();xhr.open('GET','https://ext-api.max.ru/v3/digital-id/config');const next=xhr.send();h.window.__labReply(old.id,{status:200,body:'private-old-response'},null,old.page);await cancelled;assert.equal(loaded,0);h.respond('new-response');await next;assert.equal(loaded,1);assert.equal(xhr.responseText,'new-response');});
test('missing protected token exposes the official PIN recovery code; response from another page is ignored',async()=>{const h=host();h.window.WebViewHandler.postEvent('WebAppBiometryRequestAuth','{"requestId":"synthetic"}');const m=h.native[0];h.window.__labReply(m.id,{token:'wrong-page-token'},null,'wrong-page');assert.equal(h.replies.length,0);h.window.__labReply(m.id,null,'biometry_token_not_found',m.page);await new Promise(r=>setImmediate(r));assert.equal(h.replies[0][1].error.code,'client.biometry_request_auth.token_not_found');});

test('biometric replacement keeps clear and save replies separate across activation',async()=>{
 const h=host(),event='WebAppBiometryUpdateToken';
 const post=(requestId,token)=>h.window.WebViewHandler.postEvent(event,JSON.stringify({requestId,token}));
 post('clear',null);
 const clear=h.native[0];
 assert.equal(clear.args.args.token,null);
 await new Promise(resolve=>setImmediate(resolve));
 assert.equal(h.replies.length,0);
 h.window.__labReply(clear.id,{status:'removed'},null,clear.page);
 await new Promise(resolve=>setImmediate(resolve));
 assert.equal(h.replies[0][1].requestId,'clear');
 post('save','synthetic');
 const save=h.native[1];
 assert.notEqual(save.id,clear.id);
 assert.equal(save.page,clear.page);
 h.window.__labReply(clear.id,null,'biometry_denied',clear.page);
 h.window.__labReply(save.id,{status:'updated'},null,save.page);
 await new Promise(resolve=>setImmediate(resolve));
 assert.equal(h.replies.length,2);
 assert.equal(h.replies[1][1].requestId,'save');
 assert.equal(h.replies[1][1].status,'updated');
});

test('OLED chrome does not observe scrolling or sample page content',()=>{
 const events=[];
 const document={readyState:'complete',documentElement:{},addEventListener:name=>events.push(name)};
 class MutationObserver{constructor(){throw Error('Appearance must not observe the page');}}
 const h=host({document,MutationObserver});
 assert.equal(events.includes('scroll'),false);
 assert.equal(h.native.length,0);
 h.lifecycle.pagehide();
});

function fakeTimers(){let next=0;const timers=new Map();return {timers,setTimeout:(fn,ms)=>{const id=++next;timers.set(id,{fn,ms});return id;},clearTimeout:id=>timers.delete(id)};}
test('delete confirmation has a bounded longer wait; normal reads retain their timeout',async()=>{
 const clock=fakeTimers(),h=host(clock);const deleting=h.window.fetch('https://ext-api.max.ru/v3.1/digital-id/delete-profile',{method:'DELETE'});assert.equal([...clock.timers.values()][0].ms,120000);h.respond('',204);assert.equal((await deleting).status,204);assert.equal(clock.timers.size,0);
 const reading=h.window.fetch('https://ext-api.max.ru/v3.1/digital-id/security-status');assert.equal([...clock.timers.values()][0].ms,30000);h.respond('{}');await reading;assert.equal(clock.timers.size,0);
});
test('delete confirmation cancellation is a local rejection without a fabricated HTTP success',async()=>{
 const h=host(),p=h.window.fetch('https://ext-api.max.ru/v3.1/digital-id/delete-profile',{method:'DELETE'}),m=h.native[0];h.window.__labReply(m.id,null,'profile_delete_cancelled',m.page);await assert.rejects(p,/profile_delete_cancelled/);assert.equal(h.direct.length,0);assert.equal(h.native.length,1);
});
test('timed out consent notifies native to cancel the exact request; a late approval cannot resolve it',async()=>{
 const clock=fakeTimers(),h=host(clock),p=h.window.fetch('https://ext-api.max.ru/v3.1/digital-id/delete-profile',{method:'DELETE'}),request=h.native[0];const rejected=assert.rejects(p,/native_timeout/);[...clock.timers.values()][0].fn();await rejected;
 const cancel=h.native.at(-1);assert.equal(cancel.action,'cancelRequest');assert.equal(cancel.page,request.page);assert.deepEqual(JSON.parse(JSON.stringify(cancel.args)),{id:request.id});h.window.__labReply(request.id,{status:204,body:''},null,request.page);assert.equal(h.native.length,2);assert.equal(h.direct.length,0);
});
test('pagehide cancels pending deletion consent without exporting the URL or body again',async()=>{
 const h=host(),p=h.window.fetch('https://ext-api.max.ru/v3.1/digital-id/delete-profile',{method:'DELETE'}),request=h.native[0];const rejected=assert.rejects(p,/page_closed/);h.lifecycle.pagehide();await rejected;const cancel=h.native.at(-1);assert.equal(cancel.action,'cancelRequest');assert.equal(cancel.args.id,request.id);assert.deepEqual(Object.keys(cancel.args),['id']);
});
test('cancelled XHR deletion emits error, never load or a successful status',async()=>{
 const h=host(),xhr=new h.window.XMLHttpRequest();let loaded=0,errors=0; xhr.onload=()=>loaded++;xhr.onerror=()=>errors++;xhr.open('DELETE','https://ext-api.max.ru/v3.1/digital-id/delete-profile');const pending=xhr.send(),request=h.native[0];h.window.__labReply(request.id,null,'profile_delete_cancelled',request.page);await pending;assert.equal(errors,1);assert.equal(loaded,0);assert.equal(xhr.status,0);
});

test('fetch abort cancels deletion consent before any late native reply',async()=>{
 const h=host(),controller=new AbortController(),p=h.window.fetch('https://ext-api.max.ru/v3.1/digital-id/delete-profile',{method:'DELETE',signal:controller.signal}),request=h.native[0];const rejected=assert.rejects(p,{name:'AbortError'});controller.abort();await rejected;assert.equal(h.native.at(-1).action,'cancelRequest');assert.equal(h.native.at(-1).args.id,request.id);h.window.__labReply(request.id,{status:204,body:''},null,request.page);assert.equal(h.direct.length,0);
});
test('already aborted delete fetch does not reach native',async()=>{
 const h=host(),controller=new AbortController();controller.abort();await assert.rejects(h.window.fetch('https://ext-api.max.ru/v3.1/digital-id/delete-profile',{method:'DELETE',signal:controller.signal}),{name:'AbortError'});assert.equal(h.native.length,0);assert.equal(h.direct.length,0);
});
test('XHR abort dismisses consent and completes with abort, not load',async()=>{
 const h=host(),xhr=new h.window.XMLHttpRequest();let aborted=0,loaded=0; xhr.onabort=()=>aborted++;xhr.onload=()=>loaded++;xhr.open('DELETE','https://ext-api.max.ru/v3.1/digital-id/delete-profile');const p=xhr.send(),request=h.native[0];xhr.abort();await p;assert.equal(h.native.at(-1).action,'cancelRequest');assert.equal(h.native.at(-1).args.id,request.id);assert.equal(aborted,1);assert.equal(loaded,0);assert.equal(xhr.status,0);
});
test('reusing XHR for another request cancels previous pending deletion consent',async()=>{
 const h=host(),xhr=new h.window.XMLHttpRequest();xhr.open('DELETE','https://ext-api.max.ru/v3.1/digital-id/delete-profile');const old=xhr.send(),request=h.native[0];xhr.open('GET','https://ext-api.max.ru/v3/digital-id/config');assert.equal(h.native.at(-1).action,'cancelRequest');assert.equal(h.native.at(-1).args.id,request.id);const next=xhr.send();h.respond('{}');await Promise.all([old,next]);assert.equal(xhr.status,200);
});
test('abort after a finished request does not cancel unrelated native work',async()=>{
 const h=host(),controller=new AbortController(),p=h.window.fetch('https://ext-api.max.ru/v3.1/digital-id/security-status',{signal:controller.signal});h.respond('{}');await p;const count=h.native.length;controller.abort();assert.equal(h.native.length,count);
});

test('XHR reuse between direct and native routes cannot send the next body to the old transport',async()=>{
 const instances=[];class Direct extends EventTarget{constructor(){super();instances.push(this);this.status=0;}open(method,url){this.method=method;this.url=url;}abort(){this.aborted=true;this.dispatchEvent(new Event('abort'));}send(body){this.sent=body;}}
 const h=host({NativeXHR:Direct}),xhr=new h.window.XMLHttpRequest();xhr.open('GET','https://public.test/resource');const direct=instances[0];xhr.open('DELETE','https://ext-api.max.ru/v3.1/digital-id/delete-profile');const pending=xhr.send('synthetic-body'),request=h.native[0];assert.equal(direct.aborted,true);assert.equal(direct.sent,undefined);assert.equal(request.action,'http');assert.equal(request.args.body,'synthetic-body');h.window.__labReply(request.id,null,'profile_delete_cancelled',request.page);await pending;
 xhr.open('GET','https://public.test/second');await xhr.send('new-direct-body');assert.equal(instances[1].sent,'new-direct-body');assert.equal(h.native.length,1);
 direct.status=999;direct.dispatchEvent(new Event('load'));assert.equal(xhr.status,0);
});
