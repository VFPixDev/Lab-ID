import {randomBytes} from 'node:crypto';
import {callbackUrl,callbackExpired,callbackLaunch,launchGosuslugiError} from './max-callback.ts';
import {consumeEsiaCallback} from './esia-callback.mjs';
import {exclusive} from './security.mjs';

export function nativeCallbackUrl(raw){
  if(typeof raw!=='string'||raw.length>20000)throw Error('invalid_callback');
  let u;try{u=new URL(raw);}catch{throw Error('invalid_callback');}
  if(u.protocol==='max:'&&u.hostname==='max.ru'&&!u.username&&!u.password&&!u.port)u=new URL('https://max.ru'+u.pathname+u.search+u.hash);
  // The known type-4 flow is kept narrow. An unobserved native callback type
  // fails closed instead of adding a speculative MAX operation.
  try{return callbackUrl(u.href);}catch{throw Error('invalid_callback');}
}

export class NativePairing {
  constructor({now=Date.now}={}){this.now=now;this.pending=new Map();}
  start(s){
    for(const [key,item]of this.pending)if(item.expires<=this.now()||item.s===s)this.pending.delete(key);
    if(this.pending.size>=64)throw Error('operation_busy');
    if(!s.record.token||s.closed)throw Error('login_required');
    const ticket=randomBytes(32).toString('hex');
    this.pending.set(ticket,{s,token:s.record.token,device:s.record.deviceId,expires:this.now()+300000});
    s.audit.log('native.pair_started');return {link:'labid://pair#'+ticket};
  }
  finish(ticket){
    if(typeof ticket!=='string'||!/^[a-f0-9]{64}$/.test(ticket))throw Error('native_pair_expired');
    const item=this.pending.get(ticket);this.pending.delete(ticket);
    if(!item||item.expires<=this.now()||item.s.closed||item.s.record.expiresAt<=this.now()||item.token!==item.s.record.token||item.device!==item.s.record.deviceId)throw Error('native_pair_expired');
    item.s.audit.log('native.pair_finished');return item.s;
  }
  export(ticket){
    const s=this.finish(ticket);
    // Explicit owner transfer of this MAX binding, not a vault dump. Passkey
    // credentials/biometry ID token, access secrets and OAuth callbacks never
    // leave the server. Native ID unlock is established via the real PIN/LA.
    s.audit.log('native.binding_exported');
    const r=s.record;
    return {version:1,token:r.token,deviceId:r.deviceId,userAgent:r.userAgent||'Lab ID',osVersion:r.osVersion||'iOS',storage:structuredClone(r.storage||{})};
  }
}

export function startNativePhoto(s,{now=Date.now}={}){
  if(s.callbackBusy)throw Error('operation_busy');
  if(!s.record.token||s.closed)throw Error('login_required');
  // The official photo app link has no caller-provided OAuth state. Authorize
  // one native photo return explicitly before opening it, bind that permission
  // to this live MAX session/device, and let MAX validate the actual code.
  s.nativePhoto={expires:now()+20*60000,token:s.record.token,device:s.record.deviceId};
  s.audit.log('native.photo_started');return {link:'labid://photo'};
}

export async function cancelNativePhoto(s){return exclusive(s,'callbackBusy',async()=>{delete s.nativePhoto;s.audit.log('native.photo_cancelled');});}

export async function consumeNativeCallback(s,raw,save,{now=Date.now}={}){
  const link=nativeCallbackUrl(raw);
  // Document linking ALWAYS keeps its exact prepared ESIA state check. Never
  // downgrade a state mismatch to the separate photo permission.
  if(s.record.esiaState)return consumeEsiaCallback(s,link,save,{now});
  return exclusive(s,'callbackBusy',async()=>{
    const grant=s.nativePhoto;
    if(!s.record.token||s.closed)throw Error('login_required');
    if(!grant||grant.expires<=now()||grant.token!==s.record.token||grant.device!==s.record.deviceId)throw Error('native_photo_not_started');
    if(callbackExpired(link,now()))throw Error('callback_expired');
    await s.connection.connect();
    if(s.closed||grant.token!==s.record.token||grant.device!==s.record.deviceId)throw Error('login_required');
    if(grant.expires<=now()||s.nativePhoto!==grant||s.record.esiaState)throw Error('native_photo_not_started');
    if(callbackExpired(link,now()))throw Error('callback_expired');
    delete s.nativePhoto;
    // A possibly accepted code is never automatically submitted twice.
    const reply=callbackLaunch(await s.connection.request(105,{url:link}));
    if(!reply)throw Error('missing_callback_launch');
    if(s.closed||grant.token!==s.record.token||grant.device!==s.record.deviceId)throw Error('login_required');
    const launch=await s.connection.launch(reply.startParam);
    s.record.guError=launchGosuslugiError(new URLSearchParams(launch.hash.slice(1)).get('WebAppData')||'',reply.startParam);
    s.nextLaunch=launch;await save(s);s.audit.log('native.photo_callback',{code:s.record.guError||'NO_ERROR_CODE'});
    return {stage:'done',error:s.record.guError};
  });
}
