import http from 'node:http';
import https from 'node:https';
import {readFile} from 'node:fs/promises';
import {randomBytes,randomUUID} from 'node:crypto';
import {join,dirname} from 'node:path';
import {fileURLToPath} from 'node:url';
import {Audit,auditContext} from './audit.mjs';
import {AuditStore} from './audit-store.mjs';
import {Vault} from './vault.mjs';
import {MaxConnection,BOT_ID} from './max-connection.mjs';
import {rotateAuthenticatedSession} from './auth-session.mjs';
import {consumeEsiaCallback,cancelEsiaWait} from './esia-callback.mjs';
import {checkPhotoStatus} from './photo-status.mjs';
import {NativePairing,startNativePhoto,cancelNativePhoto,consumeNativeCallback} from './native-flow.mjs';
import {securityHeaders,RateLimiter,boundedBytes,loginQrLink,esiaStateFromReply,declaredOrigin,idAction,exclusive} from './security.mjs';
import {apiTarget,assetTarget,inlineJson} from './proxy-policy.mjs';
import {normalizePhone,captchaEmbeddable,beginPhoneAuth,requestAuthCode} from './auth-flow.mjs';
import QRCode from 'qrcode';
import {WebAuthn} from './webauthn.mjs';
import {Access,appendCookie} from './access.mjs';
const root=dirname(dirname(fileURLToPath(import.meta.url))),port=Number(process.env.PORT||8787),origin=declaredOrigin(process.env.PUBLIC_ORIGIN||`http://localhost:${port}`);
const vault=new Vault(process.env.DATA_DIR||join(root,'data'));await vault.init();
const auditStore=new AuditStore(process.env.AUDIT_DIR||join(root,'logs'));
const access=new Access(vault.directory,origin,{enabled:origin.startsWith('https:')||process.env.ACCESS_MODE==='required'}),accessAudit=new Audit({store:auditStore});
const webauthn=new WebAuthn(origin);
const nativePairing=new NativePairing();
function nativeMode(req){return /(?:^|;\s*)lab_native=1(?:;|$)/.test(req.headers.cookie||'');}
const sessions=new Map(),sessionLoads=new Map(),assets=new Map(),limiter=new RateLimiter();const TTL=30*24*3600*1000;let assetBytes=0,activeRequests=0;
function send(res,status,value,type='application/json'){res.writeHead(status,{'Content-Type':type,'Cache-Control':'no-store','X-Content-Type-Options':'nosniff','Referrer-Policy':'no-referrer'});res.end(type==='application/json'?JSON.stringify(value):value);}
async function jsonBody(req){let bytes=0,chunks=[];for await(const chunk of req){bytes+=chunk.length;if(bytes>1024*1024)throw Error('request_too_large');chunks.push(chunk);}const data=JSON.parse(Buffer.concat(chunks).toString()||'{}');if(!data||typeof data!=='object'||Array.isArray(data))throw Error('invalid_body');return data;}
function cookie(req){const match=/(?:^|;\s*)lab_id=([a-f0-9]{64})(?:;|$)/.exec(req.headers.cookie||'');return match?.[1];}
function requireAuth(s){if(s.closed||!s.record.token||s.record.expiresAt<=Date.now()||(auditContext.getStore()?.sessionId&&auditContext.getStore().sessionId!==s.id))throw Error('login_required');}
function setCookie(res,id){appendCookie(res,`lab_id=${id}; HttpOnly; SameSite=Lax; Path=/; Max-Age=${TTL/1000}${origin.startsWith('https:')?'; Secure':''}`);}
async function session(req,res,createAllowed=true){
  const supplied=cookie(req),existing=supplied&&sessions.get(supplied);
  if(existing&&existing.record.expiresAt>Date.now()&&!existing.closed)return existing;
  if(existing){existing.closed=true;existing.connection.close();sessions.delete(supplied);}
  if(supplied&&sessionLoads.has(supplied)){const loaded=await sessionLoads.get(supplied);if(loaded.id!==supplied)setCookie(res,loaded.id);return loaded;}
  const loading=(async()=>{
    let id=supplied,record=id?await vault.load(id):null;
    if(!record){
      if(!createAllowed)throw Error('login_required');
      limiter.take('create:'+req.socket.remoteAddress,5,15*60000);limiter.take('create:global',20,15*60000);
      if(sessions.size>=256)throw Error('session_capacity');
      id=randomBytes(32).toString('hex');record={deviceId:randomUUID(),auditId:randomUUID(),expiresAt:Date.now()+TTL,userAgent:(req.headers['user-agent']||'Lab ID').slice(0,500),storage:{}};
      await vault.save(id,record);setCookie(res,id);
    }
    if(!record.auditId){record.auditId=randomUUID();await vault.save(id,record);}
    const audit=new Audit({correlationId:record.auditId,store:auditStore}),value={id,record,audit,lastSeen:Date.now()};
    value.connection=new MaxConnection(record,audit);sessions.set(id,value);return value;
  })();
  if(supplied)sessionLoads.set(supplied,loading);
  try{return await loading;}finally{if(supplied&&sessionLoads.get(supplied)===loading)sessionLoads.delete(supplied);}
}
async function save(s){if(s.closed)throw Error('login_required');await vault.save(s.id,s.record);}
async function commitAuth(s,payload,res){const token=payload?.tokenAttrs?.LOGIN?.token;if(typeof token==='string'&&token.length&&token.length<8192){await s.connection.login(token);await rotateAuthenticatedSession(s,token,{vault,sessions,setCookie,res});s.audit.log('auth.accepted',{deviceName:'Lab ID'});return {stage:'done'};}const track=payload?.passwordChallenge?.trackId;if(typeof track==='string'&&track.length&&track.length<2048){delete s.pending;delete s.pendingPhone;delete s.qr;delete s.captcha;s.challenge=track;s.pendingExpires=Date.now()+10*60000;return {stage:'password'};}if(payload?.tokenAttrs?.REGISTER)throw Error('registration_not_supported');throw Error('unknown_auth_response');}
async function processCallback(s,raw){requireAuth(s);return consumeEsiaCallback(s,raw,save);}
async function bridge(s,type,args){
  requireAuth(s);s.audit.log('bridge.request',{event:/^WebApp(?:Secure|Device)Storage(?:GetKey|SaveKey|Clear)$/.test(type)||['WebAppBiometryGetInfo','WebAppNfcGetInfo','WebAppGetLaunchContext','WebAppRequestPhone','WebAppSetupSwipesBehavior'].includes(type)?type:'unsupported_bridge',payload:args});
  const storage=s.record.storage ||= {};
  if(/^WebApp(?:Secure|Device)Storage(?:GetKey|SaveKey|Clear)$/.test(type)){
    const namespace=type.includes('Secure')?'secure':'device';storage[namespace]||={};
    if(type.endsWith('Clear')){storage[namespace]={};await save(s);return {};}
    if(typeof args.key!=='string'||args.key.length>512||['__proto__','constructor','prototype'].includes(args.key))throw Error('invalid_storage_key');
    if(type.endsWith('GetKey')){if(!Object.hasOwn(storage[namespace],args.key))return {error:{code:`client.${namespace}_storage_get_key.not_found`}};return {value:storage[namespace][args.key]};}
    if(args.value===null)delete storage[namespace][args.key];else {if(typeof args.value!=='string'||args.value.length>524288)throw Error('invalid_storage_value');if(!Object.hasOwn(storage[namespace],args.key)&&Object.keys(storage[namespace]).length>=100)throw Error('storage_limit');storage[namespace][args.key]=args.value;}
    await save(s);return {};
  }
  if(type==='WebAppBiometryGetInfo')return webauthn.info(s,args.webAuthnAvailable===true);
  if(type==='WebAppNfcGetInfo')return {available:false,enabled:false,accessRevoked:false};
  if(type==='WebAppGetLaunchContext')return {entryPoint:'default'};
  if(type==='WebAppRequestPhone'){await s.connection.connect();return s.connection.request(106,{botId:BOT_ID});}
  if(type==='WebAppSetupSwipesBehavior')return {allowVerticalSwipes:!!args.allowVerticalSwipes};
  if(type.startsWith('WebAppHapticFeedback'))return {error:{code:'client.unsupported_method.unsupported_method'}};
  return {error:{code:'client.unsupported_method.unsupported_method'}};
}
async function getAsset(path){let cached=assets.get(path);if(cached&&cached.expires>Date.now())return cached;const r=await fetch(assetTarget(path),{redirect:'manual',signal:AbortSignal.timeout(20000)});if(!r.ok)throw Error('official_asset_unavailable');const bytes=await boundedBytes(r,16*1024*1024);if(bytes.length>16*1024*1024)throw Error('asset_too_large');cached={bytes,type:r.headers.get('content-type')||'application/octet-stream',expires:Date.now()+3600000};if(assets.has(path)){assetBytes-=assets.get(path).bytes.length;assets.delete(path);}while(assets.size&&(assets.size>=200||assetBytes+bytes.length>64*1024*1024)){const oldest=assets.keys().next().value;assetBytes-=assets.get(oldest).bytes.length;assets.delete(oldest);}assets.set(path,cached);assetBytes+=bytes.length;return cached;}
async function proxy(req,res,s,u){
  requireAuth(s);const match=/^\/upstream\/([^/]+)(\/.*)$/.exec(u.pathname);if(!match)throw Error('invalid_upstream');const target=apiTarget(match[1],match[2]+u.search);if(!['GET','POST','DELETE'].includes(req.method))throw Error('method_denied');
  const forward=()=>forwardID(req,res,s,target);
  // A new state cannot be committed while an earlier callback or cancel is in flight.
  return target.pathname.endsWith('/create-esia-link')?exclusive(s,'callbackBusy',forward):forward();
}
async function forwardID(req,res,s,target){
  const data=req.method==='GET'?undefined:await jsonBody(req);
  requireAuth(s);
  const launch=s.activeLaunch||await s.connection.launch();
  requireAuth(s);
  s.activeLaunch=launch;const initData=new URLSearchParams(launch.hash.slice(1)).get('WebAppData');if(!initData)throw Error('missing_id_authorization');
  const start=Date.now(),action=idAction(target.pathname);s.audit.log('id.request',{method:req.method,action,payload:data});
  const r=await fetch(target,{method:req.method,redirect:'manual',signal:AbortSignal.timeout(25000),headers:{Authorization:'#WebAppData='+initData,Origin:'https://digital-id.max.ru',Referer:'https://digital-id.max.ru/','Content-Type':'application/json','User-Agent':s.record.userAgent},body:data?JSON.stringify(data):undefined});
  if(r.status>=300&&r.status<400)throw Error('upstream_redirect_denied');
  const text=(await boundedBytes(r,8*1024*1024)).toString();let parsed;try{parsed=JSON.parse(text);}catch{throw Error('invalid_upstream_response');}
  s.audit.log('id.response',{action,httpStatus:r.status,elapsedMs:Date.now()-start,payload:parsed});
  const createdState=target.pathname.endsWith('/create-esia-link')?esiaStateFromReply(r.ok,parsed):undefined;
  if(createdState){requireAuth(s);delete s.nativePhoto;s.record.esiaState=createdState;s.record.esiaExpiresAt=Date.now()+20*60000;delete s.record.guError;await save(s);}
  send(res,r.status,parsed);
}
async function handler(req,res){
  let actingSession,authLocked=false,pathname='';
  try{
    const u=new URL(req.url,origin);pathname=u.pathname;
    if(u.pathname==='/health')return send(res,200,{ok:true,name:'Lab ID'});
    // Validate Host as well as Origin to prevent DNS rebinding of a local service.
    if(req.headers.host!==new URL(origin).host)return send(res,403,{error:'host_denied'});
    if(req.method!=='GET'&&req.headers.origin!==origin)return send(res,403,{error:'origin_denied'});
    if(req.method==='GET'&&req.headers['sec-fetch-site']==='cross-site'&&(u.pathname.startsWith('/api/')||u.pathname.startsWith('/upstream/')))return send(res,403,{error:'cross_site_denied'});
    limiter.take('http:'+req.socket.remoteAddress,600,60000);
    if(req.method!=='GET'&&Number(req.headers['content-length']||0)>1024*1024)throw Error('request_too_large');
    if(req.method==='POST'&&!/^application\/json(?:;|$)/i.test(req.headers['content-type']||''))throw Error('invalid_content_type');
    if(req.method==='GET'&&['/native','/native-pair','/native-return'].includes(u.pathname))appendCookie(res,`lab_native=1; HttpOnly; SameSite=Lax; Path=/; Max-Age=${TTL/1000}${origin.startsWith('https:')?'; Secure':''}`);
    // The transfer capability is minted only by an authenticated owner and is
    // one-use. It transfers the MAX binding cookie, never the outer access gate.
    if(u.pathname==='/api/native/pair/finish'&&req.method==='POST'){
      limiter.take('native-pair:peer:'+req.socket.remoteAddress,8,60000);
      const paired=nativePairing.finish((await jsonBody(req)).ticket);res.labSession=paired;setCookie(res,paired.id);return send(res,200,{ok:true});
    }
    if(u.pathname==='/api/native/pair/export'&&req.method==='POST'){
      limiter.take('native-pair:peer:'+req.socket.remoteAddress,8,60000);
      return send(res,200,nativePairing.export((await jsonBody(req)).ticket));
    }
    const accessState=await access.state(req,res);
    if(u.pathname==='/api/access/status'&&req.method==='GET')return send(res,200,accessState);
    if(u.pathname==='/api/access/login'&&req.method==='POST'){
      if(!access.enabled)return send(res,200,{ok:true});
      const start=Date.now();accessAudit.log('access.login.start');
      try{limiter.take('access:global',6,60000);limiter.take('access:hour',30,3600000);await access.login((await jsonBody(req)).password,res);
        accessAudit.log('access.login.finish',{status:'success',elapsedMs:Date.now()-start});return send(res,200,{ok:true});
      }catch(e){accessAudit.log('access.login.finish',{status:'failed',elapsedMs:Date.now()-start});throw e;}
    }
    if(u.pathname==='/api/access/logout'&&req.method==='POST'){access.clear(res);accessAudit.log('access.device.closed');return send(res,200,{ok:true});}
    if(u.pathname==='/access'&&req.method==='GET')return send(res,200,await readFile(join(root,'public','access.html')),'text/html; charset=utf-8');
    const accessShell=new Set(['/access.js','/style.css','/icon.svg','/favicon.png','/favicon.ico','/favicon.svg','/icon-maskable.png','/manifest.webmanifest','/sw.js','/icon-192.png','/icon-512.png','/apple-touch-icon-v4.png','/apple-touch-icon-precomposed.png','/apple-touch-icon.png','/panel.css','/app.js','/phone-format.js']);
    for(const path of ['/native-pair','/native-return','/native-flow.js'])accessShell.add(path);
    if(!accessState.authorized&&!accessShell.has(u.pathname)){
      accessAudit.log('access.request.denied',{method:req.method});
      if(req.method==='GET'&&!u.pathname.startsWith('/api/')&&!u.pathname.startsWith('/upstream/')){res.writeHead(303,{Location:'/access','Cache-Control':'no-store'});return res.end();}
      return send(res,accessState.configured?401:503,{error:accessState.configured?'access_required':'access_setup_required'});
    }
    const staticFiles={'/access.js':'access.js','/':'index.html','/app.js':'app.js','/retry.js':'retry.js','/phone-format.js':'phone-format.js','/style.css':'style.css','/id-layout.css':'id-layout.css','/panel.css':'panel.css','/favicon.png':'favicon.png','/favicon.ico':'favicon.ico','/favicon.svg':'favicon.svg','/icon-maskable.png':'icon-maskable.png','/bridge-host.js':'bridge-host.js','/webauthn.js':'webauthn.js','/manifest.webmanifest':'manifest.webmanifest','/sw.js':'sw.js','/icon.svg':'icon.svg','/icon-192.png':'icon-192.png','/icon-512.png':'icon-512.png','/apple-touch-icon-v4.png':'apple-touch-icon-v4.png','/apple-touch-icon-precomposed.png':'apple-touch-icon.png','/apple-touch-icon.png':'apple-touch-icon.png'};
    if(u.pathname==='/downloads/LabID-unsigned.ipa'&&req.method==='GET'){
      return send(res,410,{error:'download_retired'});
    }
    Object.assign(staticFiles,{'/native-pair':'native-flow.html','/native-return':'native-flow.html','/native-flow.js':'native-flow.js'});
    if(req.method==='GET'&&staticFiles[u.pathname]){const p=staticFiles[u.pathname],mime=p.endsWith('.html')?'text/html; charset=utf-8':p.endsWith('.js')?'application/javascript':p.endsWith('.css')?'text/css':p.endsWith('.png')?'image/png':p.endsWith('.svg')?'image/svg+xml':p.endsWith('.ico')?'image/x-icon':'application/manifest+json';return send(res,200,await readFile(join(root,'public',p)),mime);}
    const s=await session(req,res,!u.pathname.startsWith('/upstream/'));actingSession=s;res.labSession=s;s.lastSeen=Date.now();auditContext.getStore().sessionId=s.id;const known=new Set(['me','logs','client-event','auth/request','auth/captcha','auth/qr','auth/qr/poll','auth/code','auth/password','logout','webauthn/options','webauthn/verify','webauthn/manage','external/cancel','photo/status','native/pair/start','native/photo/start','native/photo/cancel','native/callback','callback','bridge']),name=u.pathname.slice(5),route=u.pathname.startsWith('/api/')?(known.has(name)?name.replaceAll('/','_'):'api_unknown'):u.pathname==='/id'?'id':u.pathname.startsWith('/upstream/')?'upstream':u.pathname.startsWith('/assets/')?'asset':'navigation';
    if(u.pathname.startsWith('/api/auth/')&&req.method==='POST'){const scope=u.pathname.endsWith('/poll')?'poll':u.pathname.endsWith('/request')?'request':'verify',count=scope==='poll'?60:scope==='request'?3:8;limiter.take('auth:peer:'+req.socket.remoteAddress+':'+scope,count,60000);limiter.take('auth:browser:'+s.id+':'+scope,count,60000);}
    if(req.method==='POST'&&(u.pathname.startsWith('/api/auth/')||u.pathname==='/api/logout')){if(s.authBusy)throw Error('operation_busy');s.authBusy=true;authLocked=true;}s.audit.log('http.request',{method:req.method,action:route,bytes:Number(req.headers['content-length']||0)});
    if(u.pathname==='/api/me'&&req.method==='GET')return send(res,200,{authenticated:!!s.record.token,deviceName:'Lab ID',guError:s.record.guError,esiaPending:!!s.record.esiaState&&s.record.esiaExpiresAt>Date.now(),login:s.challenge&&s.pendingExpires>Date.now()?{stage:'password'}:s.qr&&s.qr.expires>Date.now()?{stage:'qr',image:s.qr.image,link:s.qr.link,expiresAt:s.qr.expires,pollInterval:s.qr.interval}:undefined});
    if(u.pathname==='/api/photo/status'&&req.method==='POST'){requireAuth(s);limiter.take('photo:'+s.id,6,60000);return send(res,200,await checkPhotoStatus(s));}
    if(u.pathname==='/native'&&req.method==='GET'){res.writeHead(303,{Location:s.record.token?'/id':'/','Cache-Control':'no-store'});return res.end();}
    if(u.pathname==='/api/native/pair/start'&&req.method==='POST'){requireAuth(s);limiter.take('pair:'+s.id,4,60000);return send(res,200,nativePairing.start(s));}
    if(u.pathname==='/api/native/photo/start'&&req.method==='POST'){requireAuth(s);limiter.take('photo:'+s.id,6,60000);return send(res,200,startNativePhoto(s));}
    if(u.pathname==='/api/native/photo/cancel'&&req.method==='POST'){requireAuth(s);await cancelNativePhoto(s);return send(res,200,{ok:true});}
    if(u.pathname==='/api/native/callback'&&req.method==='POST'){requireAuth(s);return send(res,200,await consumeNativeCallback(s,(await jsonBody(req)).url,()=>save(s)));}
    if(u.pathname==='/api/external/cancel'&&req.method==='POST'){requireAuth(s);await cancelEsiaWait(s,()=>save(s));return send(res,200,{ok:true});}
    if(u.pathname==='/api/webauthn/manage'&&req.method==='POST'){
      requireAuth(s);const data=await jsonBody(req);
      if(data.action==='info')return send(res,200,{registered:!!s.record.biometry?.credential,tokenSaved:!!s.record.biometry?.token});
      if(!['replace','remove'].includes(data.action))throw Error('invalid_webauthn_operation');
      limiter.take('access:global',6,60000);limiter.take('access:hour',30,3600000);await access.verifyPassword(data.password);
      if(data.action==='replace')webauthn.allowReplacement(s);else await webauthn.remove(s,()=>save(s));
      s.audit.log('webauthn.management',{action:data.action});return send(res,200,{ok:true});
    }
    if(u.pathname==='/api/logs'&&req.method==='GET'){requireAuth(s);return send(res,200,{app:'Lab ID',version:'0.2.0',events:await s.audit.history()});}
    if(u.pathname==='/api/client-event'&&req.method==='POST'){
      requireAuth(s);const data=await jsonBody(req);if(!['external_ready','external_open','external_denied','external_app_attempt','external_app_fallback','external_cancel','internal_back','close_deferred','miniapp_close'].includes(data.event))throw Error('invalid_client_event');
      s.audit.log('bridge.navigation',{event:data.event,...data.code==='external_link_denied'?{code:data.code}:{},elapsedMs:Number.isFinite(data.elapsedMs)?Math.min(86400000,Math.max(0,data.elapsedMs)):0});return send(res,200,{ok:true});
    }
    if(u.pathname==='/api/auth/request'&&req.method==='POST'){
      if(s.record.token)throw Error('already_authenticated');if(Date.now()<s.resendAt)throw Error('resend_cooldown');const data=await jsonBody(req);const phone=normalizePhone(data.phone);await s.connection.connect();return send(res,200,await beginPhoneAuth(s,phone,{checkCaptcha:async url=>{
        const policy=await fetch(url,{redirect:'manual',signal:AbortSignal.timeout(15000)});
        const allowed=policy.ok&&captchaEmbeddable(policy.headers.get('content-security-policy'),origin,new URL(url).origin);await policy.body?.cancel();return allowed;
      }}));
    }
    if(u.pathname==='/api/auth/captcha'&&req.method==='POST'){
      if(s.record.token)throw Error('already_authenticated');const data=await jsonBody(req),attempt=s.captcha;delete s.captcha;
      if(!attempt||attempt.expires<Date.now())throw Error('captcha_expired');if(typeof data.token!=='string'||!data.token||data.token.length>16384)throw Error('invalid_captcha_token');
      await s.connection.connect();return send(res,200,await requestAuthCode(s,attempt.phone,attempt.type,data.token));
    }
    if(u.pathname==='/api/auth/qr'&&req.method==='POST'){
      if(s.record.token)throw Error('already_authenticated');if(s.qr&&s.qr.expires>Date.now())return send(res,200,{stage:'qr',image:s.qr.image,link:s.qr.link,expiresAt:s.qr.expires,pollInterval:s.qr.interval});
      await s.connection.connect();const reply=await s.connection.request(288);const link=loginQrLink(reply?.qrLink);
      if(typeof reply.trackId!=='string'||!reply.trackId||!Number.isFinite(reply.ttl)||reply.ttl<=0)throw Error('invalid_qr_response');
      s.qr={link,image:await QRCode.toDataURL(link,{width:300,margin:4}),trackId:reply.trackId,expires:Date.now()+Math.min(reply.ttl,600000),pollAt:0,interval:Math.min(10000,Math.max(1000,Number(reply.pollingInterval??reply.pollInterval)||3000))};
      delete s.pending;delete s.pendingPhone;delete s.pendingExpires;delete s.challenge;delete s.captcha;
      return send(res,200,{stage:'qr',image:s.qr.image,link,expiresAt:s.qr.expires,pollInterval:s.qr.interval});
    }
    if(u.pathname==='/api/auth/qr/poll'&&req.method==='POST'){
      if(s.record.token)return send(res,200,{stage:'done'});const qr=s.qr;if(!qr||qr.expires<=Date.now()){delete s.qr;throw Error('qr_expired');}
      if(qr.finishing)throw Error('qr_finishing');if(Date.now()<qr.pollAt)return send(res,200,{stage:'qr'});qr.pollAt=Date.now()+qr.interval;
      await s.connection.connect();
      if(qr.expires<=Date.now()){delete s.qr;throw Error('qr_expired');}
      const reply=await s.connection.request(289,{trackId:qr.trackId});
      if(qr.expires<=Date.now()){delete s.qr;throw Error('qr_expired');}
      if(!reply?.status?.loginAvailable)return send(res,200,{stage:'qr'});
      qr.finishing=true;try{const result=await commitAuth(s,await s.connection.request(291,{trackId:qr.trackId}),res);delete s.qr;return send(res,200,result);}catch(e){qr.finishing=false;throw e;}
    }
    if(u.pathname==='/api/auth/code'&&req.method==='POST'){if(s.record.token)throw Error('already_authenticated');const data=await jsonBody(req);if(!s.pending||Date.now()>s.pendingExpires)throw Error('auth_attempt_expired');if(typeof data.code!=='string'||!/^\d{4,8}$/.test(data.code))throw Error('invalid_code');await s.connection.connect();const reply=await s.connection.request(18,{token:s.pending,verifyCode:data.code,authTokenType:'CHECK_CODE'});return send(res,200,await commitAuth(s,reply,res));}
    if(u.pathname==='/api/auth/password'&&req.method==='POST'){if(s.record.token)throw Error('already_authenticated');const data=await jsonBody(req);if(!s.challenge||Date.now()>s.pendingExpires)throw Error('auth_attempt_expired');if(typeof data.password!=='string'||!data.password||data.password.length>2048)throw Error('invalid_password');await s.connection.connect();return send(res,200,await commitAuth(s,await s.connection.request(115,{trackId:s.challenge,password:data.password}),res));}
    if(u.pathname==='/api/logout'&&req.method==='POST'){s.closed=true;delete s.record.token;s.connection.close();await vault.remove(s.id);sessions.delete(s.id);appendCookie(res,'lab_id=; HttpOnly; SameSite=Lax; Path=/; Max-Age=0'+(origin.startsWith('https:')?'; Secure':''));return send(res,200,{ok:true});}
    if(u.pathname==='/api/webauthn/options'&&req.method==='POST'){requireAuth(s);await s.connection.connect();return send(res,200,await webauthn.options(s,await jsonBody(req),()=>save(s)));}
    if(u.pathname==='/api/webauthn/verify'&&req.method==='POST'){requireAuth(s);return send(res,200,await webauthn.verify(s,await jsonBody(req),()=>save(s)));}
    if(u.pathname==='/api/callback'&&req.method==='POST'){requireAuth(s);return send(res,200,await processCallback(s,(await jsonBody(req)).url));}
    if(u.pathname==='/api/bridge'&&req.method==='POST'){requireAuth(s);const data=await jsonBody(req);if(typeof data.type!=='string'||!/^WebApp[A-Za-z]{1,80}$/.test(data.type)||!data.args||typeof data.args!=='object'||Array.isArray(data.args))throw Error('invalid_bridge_request');return send(res,200,await bridge(s,data.type,data.args));}
    if(u.pathname.startsWith('/upstream/'))return await proxy(req,res,s,u);
    if(req.method==='GET'&&(u.pathname.startsWith('/assets/')||['/bridge.js','/favicon.png'].includes(u.pathname))){const asset=await getAsset(u.pathname);return send(res,200,asset.bytes,asset.type);}
    if(u.pathname==='/id'&&req.method==='GET'){
      if(!s.record.token){res.writeHead(303,{Location:'/'});return res.end();}
      const launch=s.nextLaunch||await s.connection.launch();delete s.nextLaunch;s.activeLaunch=launch;
      const r=await fetch('https://digital-id.max.ru/',{redirect:'manual',signal:AbortSignal.timeout(20000)});if(!r.ok)throw Error('official_page_unavailable');let html=(await boundedBytes(r,2*1024*1024)).toString();if(!html.includes('<head>')||!html.includes('/bridge.js'))throw Error('official_page_format_changed');
      const hash=new URLSearchParams(launch.hash.slice(1));hash.set('WebAppPlatform','ios');hash.set('WebAppDeviceName','Lab ID');hash.set('WebAppVersion',process.env.MAX_APP_VERSION||'26.8.8');
      // The official SPA has a root boot route; /id is our authenticated entry,
      // not a router basename. All native credentials remain in the URL fragment.
      html=html.replace(/<link\b[^>]*rel="icon"[^>]*>/gi,'').replace(/<meta\b[^>]*name="(?:theme-color|apple-mobile-web-app-status-bar-style)"[^>]*>/gi,'');
      html=html.replace('<head>','<head><script nonce="'+res.labNonce+'">window.__LAB_CONFIG='+inlineJson({deviceId:s.record.deviceId,guError:s.record.guError,esiaPending:!!s.record.esiaState&&s.record.esiaExpiresAt>Date.now(),nativeMode:nativeMode(req)})+';history.replaceState(null,"","/#"+'+inlineJson(hash.toString())+');</script><script src="/webauthn.js"></script><script src="/bridge-host.js"></script><link rel="stylesheet" href="/id-layout.css"><meta name="apple-mobile-web-app-status-bar-style" content="black-translucent"><meta name="theme-color" content="#101416"><link rel="icon" href="/favicon.png" type="image/png" sizes="32x32"><link rel="icon" href="/favicon.svg" type="image/svg+xml"><link rel="manifest" href="/manifest.webmanifest"><link rel="apple-touch-icon" sizes="180x180" href="/apple-touch-icon-v4.png"><meta name="apple-mobile-web-app-title" content="Lab ID"><meta name="apple-mobile-web-app-capable" content="yes">');
      return send(res,200,html,'text/html; charset=utf-8');
    }
    // This route is usable only if an authorized redirect really points here.
    // We do not change ESIA's signed/registered redirect_uri or claim max.ru.
    if(u.pathname==='/callback'&&req.method==='GET'){if(u.searchParams.has('code')&&u.searchParams.has('state')){if(['code','state'].some(key=>u.searchParams.getAll(key).length!==1))throw Error('invalid_callback');const link=new URL('https://max.ru/:current');for(const [key,value]of [['externalCallback','1'],['type','4'],['code',u.searchParams.get('code')],['state',u.searchParams.get('state')]])link.searchParams.set(key,value);await processCallback(s,link.href);res.writeHead(303,{Location:'/id','Cache-Control':'no-store','Referrer-Policy':'no-referrer'});return res.end();}res.writeHead(303,{Location:'/'});return res.end();}
    if(req.method==='GET'&&/^\/(?:home|onboarding|settings|loader|status|error|document|documents|qr|profile|pin|security|biometry|nfc|pass|benefit|benefits-consent)(?:\/|$)/.test(u.pathname)){res.writeHead(303,{Location:'/id','Cache-Control':'no-store'});return res.end();}
    send(res,404,{error:'not_found'});
  }catch(e){const code=typeof e.code==='string'&&/^[\w.:-]{1,100}$/.test(e.code)?e.code:typeof e.message==='string'&&/^[a-z_]{1,100}$/.test(e.message)?e.message:'request_failed';const s=sessions.get(cookie(req));s?.audit.log('server.error',{code,errorKind:e.name});if(!res.headersSent){
    if(pathname==='/id')send(res,502,'<!doctype html><html lang="ru"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><link rel="stylesheet" href="/style.css"><title>Lab ID — повторить</title><main><div class="brand">Lab ID</div><h1>Не удалось открыть ID</h1><p>Сохранённый вход оставлен. Можно повторить подключение или выйти, если MAX отозвал сессию.</p><p>Код: '+code+'</p><a href="/id">Повторить</a><button id="retry-logout">Выйти и войти заново</button><script src="/retry.js" defer></script><p><a href="/api/logs" download="lab-id-report.json">Скачать отчёт</a></p></main></html>','text/html; charset=utf-8');
    else{if(code==='rate_limited')res.setHeader('Retry-After','60');send(res,code==='login_required'?401:code==='rate_limited'?429:code==='operation_busy'?409:code==='request_too_large'?413:400,{error:code});}
  }else res.end();}finally{if(authLocked&&actingSession)delete actingSession.authBusy;}
}
const tls=process.env.TLS_CERT&&process.env.TLS_KEY?{cert:await readFile(process.env.TLS_CERT),key:await readFile(process.env.TLS_KEY)}:null;
function trackedHandler(req,res){securityHeaders(res,origin);if(activeRequests>=32){res.setHeader('Retry-After','2');send(res,503,{error:'server_busy'});return;}activeRequests++;let released=false;const release=()=>{if(!released){released=true;activeRequests--;}};res.once('finish',release);res.once('close',release);auditContext.run({requestId:randomUUID()},()=>{const start=Date.now();res.on('finish',()=>(res.labSession||sessions.get(cookie(req)))?.audit.log('http.response',{method:req.method,httpStatus:res.statusCode,elapsedMs:Date.now()-start}));void handler(req,res).catch(()=>{if(!res.headersSent)send(res,500,{error:'request_failed'});else res.end();});});}
const server=tls?https.createServer(tls,trackedHandler):http.createServer(trackedHandler);server.maxConnections=64;server.requestTimeout=30000;server.headersTimeout=10000;server.listen(port,process.env.HOST||'127.0.0.1',()=>console.log(JSON.stringify({event:'server.started',name:'Lab ID',port})));
const gc=setInterval(()=>{for(const [id,s]of sessions){if(Date.now()-s.lastSeen>30*60000){s.closed=true;s.connection.close();sessions.delete(id);}}},60000);gc.unref();
for(const signal of ['SIGTERM','SIGINT'])process.on(signal,()=>{for(const s of sessions.values())s.connection.close();server.close(()=>process.exit(0));});

