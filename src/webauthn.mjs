import {createHash} from 'node:crypto';
import {generateRegistrationOptions,verifyRegistrationResponse,generateAuthenticationOptions,verifyAuthenticationResponse} from '@simplewebauthn/server';

// Challenges and pending token updates never persist; credentials and the ID
// token persist only inside the encrypted vault. Token reads always require a
// fresh assertion. A verified UV ceremony grants only the official follow-up
// clear/replacement writes for 30 seconds, in this live MAX session.
export class WebAuthn {
  constructor(origin,{now=Date.now}={}){this.origin=new URL(origin).origin;this.rpID=new URL(origin).hostname;this.now=now;this.attempts=new WeakMap();this.writes=new WeakMap();this.replacements=new WeakMap();}
  allowReplacement(s){if(this.attempts.get(s)?.busy)throw Error('webauthn_busy');this.lock(s);this.attempts.delete(s);this.replacements.set(s,{expires:this.now()+60000,maxToken:s.record.token,id:s.record.biometry?.credential?.id});s.audit?.log('webauthn.recovery_allowed');}
  async remove(s,save){if(this.attempts.get(s)?.busy)throw Error('webauthn_busy');this.lock(s);this.attempts.set(s,{busy:true});this.replacements.delete(s);const previous=s.record.biometry;delete s.record.biometry;try{await save();s.audit?.log('webauthn.binding_removed');}catch(e){s.record.biometry=previous;throw e;}finally{this.attempts.delete(s);}}
  lock(s){this.writes.delete(s);}
  allowWrites(s,remaining=2){this.writes.set(s,{expires:this.now()+30000,remaining,clearAllowed:remaining===2,maxToken:s.record.token,id:s.record.biometry.credential.id,counter:s.record.biometry.credential.counter});}
  async #followupWrite(s,token,save){
    const grant=this.writes.get(s),b=s.record.biometry;
    if(!grant||s.closed||grant.expires<=this.now()||grant.remaining<=0||grant.maxToken!==s.record.token||grant.id!==b?.credential?.id||grant.counter!==b?.credential?.counter){this.lock(s);return null;}
    // A replacement ends the sequence. Clearing consumes one write, then only
    // a replacement may follow; neither path releases a token to the client.
    if(!token&&!grant.clearAllowed){this.lock(s);return null;}
    if(!token)grant.clearAllowed=false;
    if(token||--grant.remaining<=0)this.lock(s);
    const previous=s.record.biometry,next={...previous};if(token)next.token=token;else delete next.token;
    s.record.biometry=next;const started=this.now();
    try{await save();s.audit?.log('webauthn.followup_write',{status:token?'updated':'removed',elapsedMs:this.now()-started});return {status:token?'updated':'removed'};}
    catch(e){s.record.biometry=previous;this.lock(s);throw e;}
  }
  info(s,available=false){const b=s.record.biometry;return {available:!!available,accessRequested:!!b?.credential,accessGranted:!!b?.credential,type:['unknown'],tokenSaved:!!b?.token,deviceId:s.record.deviceId};}
  #checkBinding(s,binding){
    if(s.closed||!s.record.token||s.record.token!==binding.maxToken||
       s.record.deviceId!==binding.deviceId||s.record.expiresAt<=this.now())throw Error('login_required');
  }
  async options(s,params={},save=async()=>{}){
    if(this.attempts.get(s)?.busy)throw Error('webauthn_busy');
    const binding={maxToken:s.record.token,deviceId:s.record.deviceId};
    this.#checkBinding(s,binding);
    // Reserve the ceremony before the first asynchronous options generator.
    // A competing request must never replace a verification in progress.
    const pending={busy:true};
    this.attempts.set(s,pending);
    try{return await this.#createOptions(s,params,save,binding);}
    finally{if(this.attempts.get(s)===pending)this.attempts.delete(s);}
  }
  async #createOptions(s,{operation,token,followup=false},save,binding){
    if(token===null)token='';
    let options;
    let replacement;
    if(operation==='register'||operation==='replace'){
      if(operation==='replace'){replacement=this.replacements.get(s);this.replacements.delete(s);if(!replacement||replacement.expires<=this.now()||replacement.maxToken!==s.record.token||replacement.id!==s.record.biometry?.credential?.id)throw Error('webauthn_recovery_required');}
      else if(s.record.biometry?.credential)throw Error('webauthn_already_registered');
      options=await generateRegistrationOptions({rpName:'Lab ID',rpID:this.rpID,userName:'Lab ID',userID:new Uint8Array(createHash('sha256').update(s.record.deviceId).digest()),attestationType:'none',authenticatorSelection:{authenticatorAttachment:'platform',residentKey:'preferred',userVerification:'required'},supportedAlgorithmIDs:[-7,-257],timeout:60000});
    }else{
      if(!['access','authenticate','update'].includes(operation))throw Error('invalid_webauthn_operation');
      const credential=s.record.biometry?.credential;if(!credential)throw Error('webauthn_not_registered');
      if(operation==='authenticate'&&!s.record.biometry.token)throw Error('biometry_token_not_found');
      if(operation==='update'&&(typeof token!=='string'||token.length>8192))throw Error('invalid_biometry_token');
      // Old open tabs expect a challenge, so only the updated client opts in
      // to a completed write response. This flag grants no authority itself.
      if(operation==='update'&&followup===true){const result=await this.#followupWrite(s,token,save);if(result)return {operation,completed:true,result};}
      options=await generateAuthenticationOptions({rpID:this.rpID,allowCredentials:[{id:credential.id,transports:credential.transports}],userVerification:'required',timeout:60000});
    }
    this.#checkBinding(s,binding);
    this.attempts.set(s,{operation,binding,challenge:options.challenge,expires:Math.min(this.now()+120000,replacement?.expires??Infinity),...replacement?{replacement}:{},...operation==='update'?{token}:{}});
    s.audit?.log('webauthn.challenge',{action:operation});return {operation,options};
  }
  async verify(s,{response}={},save=async()=>{}){
    const attempt=this.attempts.get(s);if(attempt?.busy)throw Error('webauthn_busy');this.attempts.delete(s);
    if(!s.record.token)throw Error('login_required');
    if(!attempt||attempt.expires<=this.now())throw Error('webauthn_challenge_expired');
    this.#checkBinding(s,attempt.binding);
    // Mark verification busy before the first await, so a parallel request
    // cannot replace credentials/counters or race a token mutation.
    this.attempts.set(s,{busy:true});const started=this.now();
    try{
      if(!response||response.type!=='public-key'||typeof response.id!=='string')throw Error('invalid_webauthn_response');
      const clientData=JSON.parse(Buffer.from(response.response?.clientDataJSON||'','base64url').toString());
      if(clientData.crossOrigin===true||clientData.topOrigin)throw Error('webauthn_cross_origin_denied');
      const expected={response,expectedChallenge:attempt.challenge,expectedOrigin:this.origin,expectedRPID:this.rpID,requireUserVerification:true};
      let next;
      if(attempt.operation==='register'||attempt.operation==='replace'){
        if(attempt.operation==='replace'){if(attempt.replacement.maxToken!==s.record.token||attempt.replacement.id!==s.record.biometry?.credential?.id)throw Error('webauthn_recovery_required');}
        else if(s.record.biometry?.credential)throw Error('webauthn_already_registered');
        const result=await verifyRegistrationResponse({...expected,supportedAlgorithmIDs:[-7,-257]});
        if(!result.verified||!result.registrationInfo.userVerified)throw Error('webauthn_verification_failed');
        const {credential,credentialDeviceType,credentialBackedUp}=result.registrationInfo;
        next={credential:{...credential,publicKey:Buffer.from(credential.publicKey).toString('base64url')},deviceType:credentialDeviceType,backedUp:credentialBackedUp,...attempt.operation==='replace'&&s.record.biometry?.token?{token:s.record.biometry.token}:{}};
      }else{
        const existing=s.record.biometry?.credential;if(!existing||existing.id!==response.id)throw Error('webauthn_credential_mismatch');
        const result=await verifyAuthenticationResponse({...expected,credential:{...existing,publicKey:new Uint8Array(Buffer.from(existing.publicKey,'base64url'))}});
        if(!result.verified||!result.authenticationInfo.userVerified)throw Error('webauthn_verification_failed');
        next={...s.record.biometry,credential:{...existing,counter:result.authenticationInfo.newCounter},deviceType:result.authenticationInfo.credentialDeviceType,backedUp:result.authenticationInfo.credentialBackedUp};
        if(attempt.operation==='update'){if(attempt.token)next.token=attempt.token;else delete next.token;}
      }
      this.#checkBinding(s,attempt.binding);
      if(attempt.expires<=this.now())throw Error('webauthn_challenge_expired');
      const previous=s.record.biometry;s.record.biometry=next;
      try{await save();}catch(e){s.record.biometry=previous;throw e;}
      this.#checkBinding(s,attempt.binding);
      s.audit?.log('webauthn.verified',{action:attempt.operation,elapsedMs:this.now()-started});
      if(attempt.operation!=='update')this.allowWrites(s);
      else if(!attempt.token)this.allowWrites(s,1);
      else this.lock(s);
      if(attempt.operation==='authenticate')return {token:next.token};
      if(attempt.operation==='update')return {status:next.token?'updated':'removed'};
      return this.info(s,true);
    }catch(e){this.lock(s);s.audit?.log('webauthn.rejected',{action:attempt.operation,elapsedMs:this.now()-started,errorKind:e.name});throw Error('webauthn_verification_failed');}
    finally{this.attempts.delete(s);}
  }
}
