// Value logging is an allowlist, not a best-effort blacklist. Unknown values
// become type/length metadata, including documents and future credential fields.
import {AsyncLocalStorage} from 'node:async_hooks';
import {randomUUID} from 'node:crypto';
export const auditContext=new AsyncLocalStorage();
const safeKeys=new Set(['opcode','seq','cmd','httpStatus','elapsedMs','bytes','status','error','errorKind','code','action','method','available','enabled','accessRequested','accessGranted','tokenSaved','stage','event','phase','deviceName','hasPhoto']);
const structuralKeys=new Set([...safeKeys,'payload','data','result','response','metadata','token','password','verifyCode','phone','identifier','source','type','deviceId','device_id','requestId','queryId','botId','startParam','url','link','qrLink','trackId','passwordChallenge','tokenAttrs','LOGIN','REGISTER','profile','contact','storage','secure','device','key','value','document','number','fullName','names','photoHash','photo_hash','config','status','userAgent','deviceType','pushDeviceType','locale','deviceLocale','osVersion','headerUserAgent','isPwa','appVersion','screen','timezone','accessGranted','expiresAt','ttl','pollInterval','pollingInterval','codeLength','altActionDuration']);
const safeCodes=new Set(('already_authenticated asset_path_denied asset_too_large auth_attempt_expired biometry_token_not_found call_out_not_supported callback_expired callback_state_mismatch captcha_destination_denied captcha_expired invalid_biometry_token invalid_body invalid_bridge_request invalid_captcha_token invalid_client_event invalid_code invalid_password invalid_phone invalid_qr_response invalid_storage_key invalid_storage_value invalid_type invalid_upstream invalid_upstream_response invalid_vault_key invalid_webauthn_operation invalid_webauthn_response login_required max_connection_failed max_disconnected max_not_connected max_request_failed max_send_failed max_timeout method_denied missing_auth_token missing_callback_launch missing_id_authorization official_asset_unavailable official_page_format_changed official_page_unavailable native_pair_expired native_photo_not_started photo_check_failed phone_auth_origin_not_allowed qr_already_active qr_expired qr_finishing registration_not_supported request_too_large resend_cooldown storage_limit unexpected_id_destination unexpected_origin unexpected_path unexpected_qr_destination unknown_auth_response upstream_address_denied upstream_host_denied upstream_path_denied upstream_redirect_denied vault_read_failed webauthn_already_registered webauthn_busy webauthn_challenge_expired webauthn_credential_mismatch webauthn_cross_origin_denied webauthn_not_registered webauthn_verification_failed rate_limited operation_busy invalid_callback session_capacity vault_capacity upstream_response_too_large invalid_content_type invalid_origin server_busy MAX_ERROR NO_ERROR_CODE ERROR_PHONE_MISMATCH ERROR_PHONE_NO_GRANTS ERROR_DIFFERENT_PHOTO_ALREADY_EXISTS ERROR_ACCESS_DENIED ERROR_ACCOUNT_NOT_TRUSTED ERROR_STATE_NOT_FOUND ERROR_ACCOUNT_ALREADY_TAKEN ERROR_OID_MISMATCH ERROR_UID_MISMATCH ERROR_DIFFERENT_ACCOUNT_ALREADY_BOUND ERROR_UNKNOWN captcha.validation-failed password2fa.wrong external_link_denied socket_error invalid_frame').split(' '));
const safeText={method:new Set(['GET','POST','DELETE']),status:new Set(['success','failed','ok','pending','updated','removed','not_found','valid','lite_valid','invalid','device_mismatch','photo_created','unknown']),stage:new Set(['phone','code','password','captcha','qr','done']),errorKind:new Set(['Error','TypeError','SyntaxError','RangeError','DOMException']),phase:new Set(['start','finish'])};
export function summarize(value, key='', depth=0, budget={remaining:256}) {
  if(depth>5)return '[depth]';
  if(value===null||value===undefined)return value??null;
  if(value instanceof Uint8Array)return {type:'bytes',length:value.length};
  if(Array.isArray(value))return {type:'array',length:value.length};
  if(typeof value==='object'){
    const result={};let count=0;
    for(const k in value){
      if(!Object.hasOwn(value,k))continue;
      if(count>=60||budget.remaining<=0){result.truncated=true;break;}
      budget.remaining--;
      const field=structuralKeys.has(k)?k:'';
      result[field||`field_${count}`]=summarize(value[k],field,depth+1,budget);
      count++;
    }
    return result;
  }
  if(depth<=1&&safeKeys.has(key)&&key!=='code'&&typeof value==='number'&&Number.isFinite(value)&&value>=0&&value<=86400000)return value;
  if(depth<=1&&safeKeys.has(key)&&typeof value==='boolean')return value;
  if(key==='deviceName'&&value==='Lab ID')return value;
  if(typeof value==='string'&&((['code','error'].includes(key)&&safeCodes.has(value))||safeText[key]?.has(value)))return value;
  if(depth<=1&&['action','event'].includes(key)&&typeof value==='string'&&/^[A-Za-z_][\w.:-]{0,99}$/.test(value))return value;
  return {type:typeof value,...typeof value==='string'?{length:value.length}:{}};
}
export class Audit {
  constructor({correlationId=randomUUID(),store}={}){this.events=[];this.correlationId=correlationId;this.store=store;}
  log(event,details={}){
    const entry={time:new Date().toISOString(),event,correlationId:this.correlationId,requestId:auditContext.getStore()?.requestId,details:summarize(details)};
    process.stdout.write(JSON.stringify(entry)+'\n');
    if(!this.store){
      this.events.push(entry);if(this.events.length>2000)this.events.shift();
    }else{
      // Logging failures must not throw from a socket or HTTP finish callback.
      // Never print the storage error, which may contain a private path.
      try{this.store.append(entry);this.storeFailed=false;}
      catch{
        if(!this.storeFailed)process.stderr.write(JSON.stringify({event:'audit.write_failed',time:entry.time,correlationId:this.correlationId})+'\n');
        this.storeFailed=true;
      }
    }
    return entry;
  }
  history(){return this.store?this.store.history(this.correlationId):Promise.resolve(this.events);}
}
