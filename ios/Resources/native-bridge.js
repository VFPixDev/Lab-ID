/* Runs only on the official digital-id.max.ru main frame. No site proxy. */
(()=>{
 const pending=new Map(),page=window.__labPageNonce||crypto.randomUUID();delete window.__labPageNonce;let sequence=0;
 const cancel=id=>{try{window.webkit.messageHandlers.lab.postMessage({id:0,page,action:'cancelRequest',args:{id}});}catch{}};
 const abortError=()=>Object.assign(Error('request_aborted'),{name:'AbortError'});
 function call(action,args,signal){return new Promise((resolve,reject)=>{
  if(signal?.aborted){reject(abortError());return;}
  const id=++sequence,timeout=action==='http'&&typeof args.method==='string'&&args.method.toUpperCase()==='DELETE'?120000:30000;
  const cleanup=()=>signal?.removeEventListener('abort',abort),abort=()=>{const p=pending.get(id);if(!p)return;pending.delete(id);clearTimeout(p.timer);cleanup();cancel(id);reject(abortError());};
  const timer=setTimeout(()=>{pending.delete(id);cleanup();cancel(id);reject(Error('native_timeout'));},timeout);pending.set(id,{resolve,reject,timer,cleanup});signal?.addEventListener('abort',abort,{once:true});window.webkit.messageHandlers.lab.postMessage({id,page,action,args});
 });}
 window.__labReply=(id,value,error,replyPage)=>{if(replyPage!==page)return;const p=pending.get(id);if(!p)return;pending.delete(id);clearTimeout(p.timer);p.cleanup();if(error)p.reject(Error(error));else p.resolve(value);};
 window.__labInstallStorage?.((key,value)=>call('localStorage',{key,value}));
 const allowed=new Set(['ext-api.max.ru','ext-api2.max.ru','ep.oneme.ru','ext-service.oneme.ru','digital-id.max.ru']);
 function target(raw){const u=new URL(raw,location.href);if(u.protocol!=='https:'||!allowed.has(u.hostname)||u.username||u.password||u.port||u.hash)return null;u.pathname=u.pathname.replace('/api/esia/v1/','/api/esia/v2/');return /^\/(?:v[234](?:\.\d+)?\/digital-id\/|digital-id-verify-photo|api\/esia\/v2\/)/.test(u.pathname)?u.href:null;}
 const fetchOriginal=window.fetch.bind(window);
 window.fetch=async(input,options={})=>{const url=target(typeof input==='string'?input:input.url);if(!url)return fetchOriginal(input,options);const method=options.method||input.method||'GET';const body=options.body??(input instanceof Request?await input.clone().text():null);const r=await call('http',{url,method,body},options.signal??input.signal);return new Response([204,205,304].includes(r.status)?null:r.body,{status:r.status,headers:{'Content-Type':'application/json'}});};
 const XHR=window.XMLHttpRequest;
 window.XMLHttpRequest=class extends EventTarget{
  constructor(){super();this.readyState=0;this.status=0;this.responseType='';this.responseText='';this.response=null;this.upload=new EventTarget();this.timeout=0;this.withCredentials=false;}
  open(method,url,async=true){
   if(!async)throw Error('sync_xhr_unavailable');this.revision=(this.revision||0)+1;this.controller?.abort();this.controller=null;this.original?.abort();this.original=null;
   this.aborted=false;this.method=method;this.url=String(url);this.native=target(this.url);this.status=0;this.responseText='';this.response=null;
   if(!this.native){const original=new XHR(),revision=this.revision;this.original=original;for(const type of ['readystatechange','load','loadend','error','timeout','abort'])original.addEventListener(type,()=>{if(revision!==this.revision||this.original!==original)return;for(const name of ['readyState','status','statusText','response','responseURL'])this[name]=original[name];try{this.responseText=original.responseText;}catch{}this.emit(type);});original.open(method,url,true);}this.readyState=1;this.emit('readystatechange');
  }
  setRequestHeader(k,v){this.original?.setRequestHeader(k,v);}
  getResponseHeader(name){return this.original?this.original.getResponseHeader(name):name.toLowerCase()==='content-type'?'application/json':null;}
  getAllResponseHeaders(){return this.original?this.original.getAllResponseHeaders():'content-type: application/json\r\n';}
  overrideMimeType(type){this.original?.overrideMimeType(type);}
  abort(){this.revision=(this.revision||0)+1;this.aborted=true;this.controller?.abort();this.original?.abort();if(!this.original){this.readyState=0;this.emit('abort');this.emit('loadend');}}
  emit(type){const e=new Event(type);this.dispatchEvent(e);this['on'+type]?.(e);}
  async send(body=null){if(this.original){this.original.responseType=this.responseType;this.original.timeout=this.timeout;this.original.withCredentials=this.withCredentials;this.original.send(body);return;}const revision=this.revision;this.controller=new AbortController();try{const r=await call('http',{url:this.native,method:this.method,body},this.controller.signal);if(this.aborted||revision!==this.revision)return;this.status=r.status;this.responseText=r.body;this.responseURL=this.native;if(this.responseType==='json'){try{this.response=JSON.parse(r.body);}catch{this.response=null;}}else this.response=this.responseType==='arraybuffer'?new TextEncoder().encode(r.body).buffer:r.body;this.readyState=4;this.emit('readystatechange');this.emit('load');}catch{if(this.aborted||revision!==this.revision)return;this.readyState=4;this.emit('readystatechange');this.emit('error');}this.emit('loadend');}
 };
 const quiet=new Set(['WebAppReady','WebAppStat','WebAppUrlInterceptor']);
 window.WebViewHandler={postEvent(type,raw){let args;try{args=JSON.parse(raw||'{}');}catch{return;}if(quiet.has(type))return;void call('bridge',{type,args}).then(result=>{if(args.requestId)window.WebApp?.receiveEvent(type,{requestId:args.requestId,...result});}).catch(error=>{const codes={WebAppBiometryRequestAuth:error.message==='biometry_token_not_found'?'client.biometry_request_auth.token_not_found':'client.biometry_request_auth.permission_denied',WebAppBiometryRequestAccess:'client.biometry_request_access.permission_denied',WebAppBiometryUpdateToken:'client.biometry_update_token.permission_denied'};if(args.requestId)window.WebApp?.receiveEvent(type,{requestId:args.requestId,error:{code:codes[type]||'client.unsupported_method.unsupported_method'}});});}};
 for(const name of ['log','warn','error','debug','info'])console[name]=()=>{};
 // Keep the official memory router. A successful launch is not proof of the requested document.
 window.__labOpenDocument=(destination)=>{
  const names={documents:['Все документы'],passport:['Паспорт РФ'],snils:['СНИЛС'],oms:['Полис ОМС']};
  const shortcuts={passport:['Паспорт','Паспорт РФ'],snils:['СНИЛС'],oms:['ОМС','Полис ОМС']};
  if(!names[destination]||typeof document==='undefined'||typeof MutationObserver==='undefined')return false;
  window.__labCancelDocuments?.();let observer,deadline,settle,done=false,lastCandidate=null,clickedDocument=false,clickedAll=false;
  const stop=()=>{done=true;observer?.disconnect();clearTimeout(deadline);clearTimeout(settle);delete window.__labCancelDocuments;};
  const finish=status=>{stop();window.webkit.messageHandlers.lab.postMessage({id:0,page,action:'navigation',args:{status,destination}});};
  const visible=b=>!b.hidden&&(!b.getClientRects||b.getClientRects().length>0)&&b.getAttribute('aria-hidden')!=='true';
  const text=b=>(b.textContent||'').replace(/\s+/g,' ').trim();
  const attempt=()=>{
   if(done)return;
   const headings=[...document.querySelectorAll('h1,h2,[role="heading"],header [class*="header__name"]')].filter(visible);
   if(headings.some(b=>names[destination].includes(text(b)))){finish('opened');return;}
   const buttons=[...document.querySelectorAll('button,[role="button"]')].filter(b=>visible(b)&&!b.disabled&&b.getAttribute('aria-disabled')!=='true');
   const matching=destination==='documents'?[]:buttons.filter(b=>shortcuts[destination].includes(text(b)));
   let candidate=matching.length===1&&!clickedDocument?matching[0]:null,all=false;
   if(!candidate&&!clickedAll&&!clickedDocument){const options=buttons.filter(b=>['Все','Все документы'].includes(text(b)));if(options.length===1){candidate=options[0];all=true;}}
   if(!candidate||candidate===lastCandidate)return;
   clearTimeout(settle);lastCandidate=candidate;
   // Let bootstrap/PIN transitions settle before clicking. Observe the destination, not the click.
   settle=setTimeout(()=>{lastCandidate=null;if(done||!visible(candidate)||candidate.disabled)return;if(all)clickedAll=true;else clickedDocument=true;candidate.click();attempt();},350);
  };
  observer=new MutationObserver(attempt);if(document.documentElement)observer.observe(document.documentElement,{subtree:true,childList:true,attributes:true});
  deadline=setTimeout(()=>{if(!done)finish('unavailable');},30000);window.__labCancelDocuments=stop;attempt();return true;
 };
 window.__labOpenDocuments=()=>window.__labOpenDocument('documents');
 let surfaceCleanup=()=>{};
 // Notify only that the layout changed; no DOM text, URLs, identity data or
 // screenshots cross this message. UIKit samples an ephemeral one-point edge.
 if(typeof document!=='undefined'&&typeof MutationObserver!=='undefined'){
  let timer;const schedule=()=>{if(timer)return;timer=setTimeout(()=>{timer=null;window.webkit.messageHandlers.lab.postMessage({id:0,page,action:'surface',args:{}});},450);};
  const observer=new MutationObserver(schedule);const start=()=>{if(document.documentElement)observer.observe(document.documentElement,{subtree:true,childList:true,attributes:true,attributeFilter:['class','style']});schedule();};
  if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',start,{once:true});else start();
  document.addEventListener('scroll',schedule,{capture:true,passive:true});
  surfaceCleanup=()=>{clearTimeout(timer);observer.disconnect();document.removeEventListener('scroll',schedule,true);document.removeEventListener('DOMContentLoaded',start);};
 }
 window.addEventListener('pagehide',()=>{window.__labCancelDocuments?.();surfaceCleanup();for(const [id,p] of pending){clearTimeout(p.timer);p.cleanup();cancel(id);p.reject(Error('page_closed'));}pending.clear();});
})();
