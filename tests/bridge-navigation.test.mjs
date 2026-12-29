import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import vm from 'node:vm';
const source=await readFile(new URL('../public/bridge-host.js',import.meta.url),'utf8');
function setup({boot=true,photoReply={status:'lite_valid'},photoWaiting=false,nativeMode=false}={}){
  const nodes=new Map(),handlers=new Map();let markup='';
  for(const key of ['dialog','#status','#external-section','#external-link','#external-hint','#return-title','#return-block','#external-cancel','#key-form','#key-status','#key-info','#key-check','#key-replace','#key-remove','#owner-password','#key-effect','#key-cancel','#access-lock','#photo-return','#install-gu','#back','#menu','#close','form','input','form button','#logout'])nodes.set(key,{hidden:false,open:false,style:{},dataset:{},showModal(){this.open=true;},close(){this.open=false;},removeAttribute(name){delete this[name];}});
  const shadow={set innerHTML(value){markup=value;},querySelector:key=>nodes.get(key)},host={style:{},attachShadow:()=>shadow};
  const moves=[],events=[],replies=[],context={URL,Request,Date,XMLHttpRequest:class {open(){}},location:{origin:'http://localhost:8787',assign:u=>moves.push(u)},window:{fetch:async(path,options)=>{if(path==='/api/client-event')events.push(JSON.parse(options.body));return {ok:true,json:async()=>({})};},WebApp:{receiveEvent:(type,result)=>replies.push({type,result})}},document:{addEventListener:(name,fn)=>handlers.set(name,fn),createElement:()=>host,body:{append(){}}},navigator:{},console:{log(){},warn(){},error(){},debug(){},info(){}},innerWidth:390,innerHeight:844};
  nodes.set('#photo-check',{hidden:false});
  for(const key of ['#native-transfer','#native-pair','#native-open','#native-status'])nodes.set(key,{hidden:false});
  context.window.__LAB_CONFIG={nativeMode};context.btoa=btoa;
  const storage=new Map(photoWaiting?[['lab-photo-wait','1']]:[]);context.sessionStorage={getItem:key=>storage.get(key),setItem:(key,value)=>storage.set(key,value),removeItem:key=>storage.delete(key)};
  const fetch=context.window.fetch;context.window.fetch=(path,options)=>path==='/api/photo/status'?Promise.resolve({ok:true,json:async()=>photoReply}):fetch(path,options);
  vm.runInNewContext(source,context);if(boot)handlers.get('DOMContentLoaded')();return {moves,events,replies,nodes,storage,markup:()=>markup,boot:()=>handlers.get('DOMContentLoaded')(),post:(type,args={})=>context.window.WebViewHandler.postEvent(type,JSON.stringify(args))};
}
test('official async open-link followed by close keeps the PWA and offers a user-clicked browser link without URL telemetry',()=>{
  const host=setup(),url='https://esia.gosuslugi.ru/login?code=synthetic-secret&state=synthetic-state';
  host.post('WebAppOpenLink',{url});host.post('WebAppClose');assert.deepEqual(host.moves,[]);assert.equal(host.nodes.get('#external-link').href,url);assert.equal(host.nodes.get('#external-section').hidden,false);assert.equal(host.nodes.get('dialog').open,true);
  assert.match(host.markup(),/target="_blank" rel="noopener noreferrer"/);assert.equal(host.markup().includes('synthetic-secret'),false);
  assert.deepEqual(host.events.map(e=>e.event),['external_ready','close_deferred']);host.nodes.get('#external-link').onclick();assert.equal(host.events.at(-1).event,'external_open');assert.equal(JSON.stringify(host.events).includes('synthetic-secret'),false);assert.equal(JSON.stringify(host.events).includes('gosuslugi.ru'),false);
});

test('native mode arms a photo return before offering the app link and keeps passkey verification in the browser',async()=>{
  const host=setup({nativeMode:true});assert.equal(host.nodes.get('#native-transfer').hidden,true);
  host.post('WebAppOpenLink',{url:'gosuslugi://trustedphoto/create'});await new Promise(resolve=>setImmediate(resolve));
  assert.deepEqual(host.moves,[]);assert.equal(host.nodes.get('#external-link').href,'labid://photo');
  host.post('WebAppOpenLink',{url:'https://esia.gosuslugi.ru/login?state=synthetic'});assert.match(host.nodes.get('#external-link').href,/^labid:\/\/external#/);assert.equal(JSON.stringify(host.events).includes('synthetic'),false);
});

test('official back button visibility and click are bridged without navigating to the login page',()=>{
  const host=setup();assert.equal(host.nodes.get('#back').hidden,true);host.post('WebAppSetupBackButton',{isVisible:true});assert.equal(host.nodes.get('#back').hidden,false);
  host.nodes.get('#back').onclick();assert.equal(host.replies.at(-1).type,'WebAppBackButtonPressed');assert.deepEqual(host.moves,[]);
  host.post('WebAppSetupBackButton',{isVisible:false});assert.equal(host.nodes.get('#back').hidden,true);const count=host.replies.length;host.nodes.get('#back').onclick();assert.equal(host.replies.length,count);
  const delayed=setup({boot:false});delayed.post('WebAppSetupBackButton',{isVisible:true});delayed.boot();assert.equal(delayed.nodes.get('#back').hidden,false);
});
test('a link received before DOM readiness is offered when the UI loads; dismissing it does not navigate away',()=>{
  const host=setup({boot:false});host.post('WebAppOpenLink',{url:'https://esia.gosuslugi.ru/login?synthetic=1'});host.post('WebAppClose');host.boot();assert.equal(host.nodes.get('dialog').open,true);
  host.nodes.get('#close').onclick();assert.equal(host.nodes.get('dialog').open,false);assert.deepEqual(host.moves,[]);
});
test('ordinary close still returns to the shell, while unapproved destinations cannot navigate',()=>{
  const close=setup();close.post('WebAppClose');assert.deepEqual(close.moves,['/']);
  for(const url of ['https://evil.test','https://gosuslugi.ru.evil.test','https://user:password@esia.gosuslugi.ru/login','https://esia.gosuslugi.ru:8443/login','javascript:alert(1)']){const host=setup();host.post('WebAppOpenLink',{url,requestId:'synthetic'});assert.deepEqual(host.moves,[]);assert.equal(host.replies[0].result.error.code,'client.open_link.not_supported');assert.equal(host.events[0].event,'external_denied');}
});

test('the exact official photo app link navigates synchronously, preserves the PWA and does not get replaced by the install fallback',()=>{
  const host=setup(),link='gosuslugi://trustedphoto/create';host.post('WebAppOpenLink',{url:link});assert.deepEqual(host.moves,[link]);
  assert.equal(host.nodes.get('#external-link').href,link);assert.equal(host.nodes.get('#external-link').target,'_self');assert.equal(host.nodes.get('form').hidden,true);assert.equal(host.nodes.get('#photo-return').hidden,false);
  assert.deepEqual(host.events.map(e=>e.event),['external_ready','external_app_attempt']);
  host.post('WebAppOpenLink',{url:'https://www.gosuslugi.ru/help/mobile'});host.post('WebAppClose');assert.deepEqual(host.moves,[link]);assert.equal(host.nodes.get('#external-link').href,link);assert.equal(host.nodes.get('dialog').open,true);
  assert.equal(host.events.some(e=>e.event==='external_app_fallback'),true);assert.equal(JSON.stringify(host.events).includes('gosuslugi:'),false);
  const delayed=setup({boot:false});delayed.post('WebAppOpenLink',{url:link});delayed.boot();assert.equal(delayed.nodes.get('#external-link').href,link);
});

test('photo exception does not permit other schemes, endpoints, parameters, credentials or encoded destinations',()=>{
  for(const url of ['gosuslugi://evil/create','gosuslugi://trustedphoto/delete','gosuslugi://trustedphoto/create?url=https://evil.test','gosuslugi://trustedphoto/create#secret','gosuslugi://user:pass@trustedphoto/create','gosuslugi://trustedphoto:443/create','javascript:alert(1)','file:///etc/passwd']){
    const host=setup();host.post('WebAppOpenLink',{url,requestId:'synthetic'});assert.deepEqual(host.moves,[]);assert.equal(host.events[0].event,'external_denied');
  }
});

test('completed linking has no paste prompt and cancelling photo clears its helper without declaring photo success',async()=>{
  const host=setup();assert.equal(host.nodes.get('#return-block').hidden,true);assert.equal(host.nodes.get('form').hidden,true);
  host.post('WebAppOpenLink',{url:'gosuslugi://trustedphoto/create'});assert.equal(host.nodes.get('#return-block').hidden,false);
  await host.nodes.get('#external-cancel').onclick();assert.equal(host.nodes.get('#return-block').hidden,true);assert.equal(host.nodes.get('#external-link').href,undefined);
  host.post('WebAppOpenLink',{url:'https://www.gosuslugi.ru/help/mobile'});assert.equal(host.nodes.get('#return-block').hidden,true);assert.deepEqual(host.moves,['gosuslugi://trustedphoto/create']);
  assert.equal(host.events.at(-1).event,'external_cancel');assert.match(host.markup(),/Заблокировать Lab ID/);assert.equal(host.markup().includes('Доступ на этом устройстве'),false);
});

test('return from photo checks MAX rather than silently reloading a lite profile; wait survives reload and cancellation',async()=>{
  const host=setup({photoWaiting:true});assert.equal(host.nodes.get('#photo-return').hidden,false);
  await host.nodes.get('#photo-return').onclick();assert.deepEqual(host.moves,[]);assert.match(host.nodes.get('#status').textContent,/не поступило/);assert.equal(host.storage.has('lab-photo-wait'),true);
  await host.nodes.get('#external-cancel').onclick();assert.equal(host.storage.has('lab-photo-wait'),false);
  const ready=setup({photoWaiting:true,photoReply:{status:'photo_created',photoAvailable:true}});await ready.nodes.get('#photo-return').onclick();assert.deepEqual(ready.moves,['/id']);assert.equal(ready.storage.has('lab-photo-wait'),false);
  const other=setup({photoWaiting:true,photoReply:{status:'device_mismatch'}});await other.nodes.get('#photo-return').onclick();assert.deepEqual(other.moves,[]);assert.match(other.nodes.get('#status').textContent,/другому устройству/);
  const ordinary=setup();await ordinary.nodes.get('#photo-check').onclick();assert.deepEqual(ordinary.moves,[]);assert.match(ordinary.nodes.get('#status').textContent,/не поступило/);
});
