import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {runInNewContext} from 'node:vm';
const script=readFileSync(new URL('../Resources/native-bridge.js',import.meta.url),'utf8');
function harness(){
 let time=0,seq=0;const timers=new Map(),observers=[],messages=[],events={};
 const dom={buttons:[],headings:[]};
 const document={documentElement:{},readyState:'loading',addEventListener(){},removeEventListener(){},querySelectorAll:s=>s.startsWith('h1')?dom.headings:dom.buttons};
 const window={__labPageNonce:'synthetic-page',fetch:async()=>new Response(''),XMLHttpRequest:class{},addEventListener:(n,f)=>events[n]=f,webkit:{messageHandlers:{lab:{postMessage:m=>messages.push(m)}}}};
 const context={window,document,MutationObserver:class{constructor(fn){this.fn=fn;this.active=false;observers.push(this);}observe(){this.active=true;}disconnect(){this.active=false;}},crypto:globalThis.crypto,location:{href:'https://digital-id.max.ru/'},URL,Response,Request,Event,EventTarget,TextEncoder,setTimeout:(fn,ms)=>{const id=++seq;timers.set(id,{fn,at:time+ms});return id;},clearTimeout:id=>timers.delete(id),console:{}};
 runInNewContext(script,context);
 const mutate=()=>{for(const o of observers)if(o.active)o.fn();};
 const advance=ms=>{const until=time+ms;while(true){const item=[...timers].filter(([,t])=>t.at<=until).sort((a,b)=>a[1].at-b[1].at)[0];if(!item)break;time=item[1].at;timers.delete(item[0]);item[1].fn();}time=until;};
 const element=(text,click=()=>{},hidden=false)=>({textContent:text,disabled:false,hidden,getAttribute:()=>null,getClientRects:()=>hidden?[]:[{}],click});
 return {window,dom,messages,events,mutate,advance,element,navigation:()=>messages.filter(m=>m.action==='navigation'),url:context.location};
}
test('signed launch already at the requested document is acknowledged without another click',()=>{
 const h=harness();h.dom.headings=[h.element('СНИЛС')];h.window.__labOpenDocument('snils');assert.equal(h.navigation().length,1);assert.equal(h.navigation()[0].args.status,'opened');assert.equal(h.navigation()[0].args.destination,'snils');
});
test('home QR is not success: delayed SNILS click is acknowledged only after the document heading appears',()=>{
 const h=harness();let clicks=0;h.window.__labOpenDocument('snils');h.advance(1000);assert.equal(h.navigation().length,0);
 h.dom.buttons=[h.element('СНИЛС',()=>clicks++)];h.mutate();h.advance(349);assert.equal(clicks,0);h.advance(1);assert.equal(clicks,1);assert.equal(h.navigation().length,0);
 h.dom.headings=[h.element('СНИЛС')];h.mutate();assert.equal(h.navigation()[0].args.status,'opened');h.advance(40000);assert.equal(h.navigation().length,1);assert.equal(h.url.href,'https://digital-id.max.ru/');
});
test('OMS missing on home goes through the real all-documents control then to the real OMS card',()=>{
 const h=harness();let all=0,oms=0;h.dom.buttons=[h.element('Все',()=>{all++;h.dom.buttons=[h.element('Полис ОМС',()=>{oms++;h.dom.headings=[h.element('Полис ОМС')];h.mutate();})];h.mutate();})];h.window.__labOpenDocument('oms');h.advance(700);assert.equal(all,1);assert.equal(oms,1);assert.equal(h.navigation()[0].args.status,'opened');
});
test('all-documents click alone is not treated as arrival',()=>{
 const h=harness();let clicks=0;h.dom.buttons=[h.element('Все',()=>clicks++)];h.window.__labOpenDocuments();h.advance(350);assert.equal(clicks,1);assert.equal(h.navigation().length,0);h.dom.headings=[h.element('Все документы')];h.mutate();assert.equal(h.navigation()[0].args.destination,'documents');
});
test('hidden or ambiguous controls cannot cause unintended document selection',()=>{
 const h=harness();let clicks=0;h.dom.buttons=[h.element('Паспорт',()=>clicks++,true)];h.window.__labOpenDocument('passport');h.advance(350);assert.equal(clicks,0);h.dom.buttons=[h.element('Паспорт',()=>clicks++),h.element('Паспорт',()=>clicks++)];h.mutate();h.advance(30000);assert.equal(clicks,0);assert.equal(h.navigation()[0].args.status,'unavailable');
});
test('a new destination cancels the previous click and timeout; leaving the page cancels all work',()=>{
 const h=harness();let wrong=0;h.dom.buttons=[h.element('СНИЛС',()=>wrong++)];h.window.__labOpenDocument('snils');h.window.__labOpenDocument('passport');h.advance(350);assert.equal(wrong,0);h.events.pagehide();h.advance(40000);assert.equal(h.navigation().length,0);
});
test('timeout exports only fixed destination and status, never document text; unsupported actions do nothing',()=>{
 const h=harness();let deleted=0;h.dom.buttons=[h.element('Удалить Цифровой ID',()=>deleted++),h.element('PRIVATE DOCUMENT VALUE')];assert.equal(h.window.__labOpenDocument('delete'),false);h.window.__labOpenDocument('passport');h.advance(30000);assert.equal(deleted,0);assert.deepEqual(JSON.parse(JSON.stringify(h.navigation()[0].args)),{status:'unavailable',destination:'passport'});assert.ok(!JSON.stringify(h.messages).includes('PRIVATE'));
});
test('a heading rendered during bootstrap cancels a pending home click',()=>{
 const h=harness();let clicks=0;h.dom.buttons=[h.element('СНИЛС',()=>clicks++)];h.window.__labOpenDocument('snils');h.dom.headings=[h.element('СНИЛС')];h.mutate();h.advance(350);assert.equal(clicks,0);assert.equal(h.navigation()[0].args.status,'opened');
});
