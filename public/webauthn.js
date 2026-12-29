(()=>{
  const decode=value=>Uint8Array.from(atob(value.replace(/-/g,'+').replace(/_/g,'/')),c=>c.charCodeAt(0));
  const encode=value=>{let raw='';for(const b of new Uint8Array(value))raw+=String.fromCharCode(b);return btoa(raw).replace(/\+/g,'-').replace(/\//g,'_').replace(/=+$/,'');};
  async function api(path,body){const r=await fetch(path,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(body)});const data=await r.json();if(!r.ok)throw Error(data.error||'webauthn_failed');return data;}
  async function available(){try{return !!(window.isSecureContext&&window.PublicKeyCredential&&await PublicKeyCredential.isUserVerifyingPlatformAuthenticatorAvailable());}catch{return false;}}
  async function ceremony(operation,token){
    const registration=operation==='register'||operation==='replace';
    if(!await available())throw Error('webauthn_unavailable');
    const result=await api('/api/webauthn/options',{operation,...operation==='update'?{token,followup:true}:{}});
    if(result.completed===true&&operation==='update')return result.result;
    const {options}=result;
    const publicKey={...options,challenge:decode(options.challenge)};
    if(registration){publicKey.user={...options.user,id:decode(options.user.id)};publicKey.excludeCredentials=(options.excludeCredentials||[]).map(c=>({...c,id:decode(c.id)}));}
    else publicKey.allowCredentials=(options.allowCredentials||[]).map(c=>({...c,id:decode(c.id)}));
    const c=await navigator.credentials[registration?'create':'get']({publicKey});if(!c)throw Error('webauthn_cancelled');
    const response={id:c.id,rawId:encode(c.rawId),type:c.type,clientExtensionResults:c.getClientExtensionResults(),authenticatorAttachment:c.authenticatorAttachment,response:{clientDataJSON:encode(c.response.clientDataJSON)}};
    if(registration){response.response.attestationObject=encode(c.response.attestationObject);response.response.transports=c.response.getTransports?.()||[];}
    else{response.response.authenticatorData=encode(c.response.authenticatorData);response.response.signature=encode(c.response.signature);response.response.userHandle=c.response.userHandle?encode(c.response.userHandle):null;}
    return api('/api/webauthn/verify',{response});
  }
  const pending=new Map();let queue=Promise.resolve();
  function perform(operation,token){
    const key=JSON.stringify([operation,operation==='update'?token??'':null]);if(pending.has(key))return pending.get(key);
    const result=queue.catch(()=>{}).then(()=>ceremony(operation,token));pending.set(key,result);queue=result;
    // Keep duplicate bridge requests on one ceremony. Different operations
    // wait for it, so they cannot overwrite each other's server challenge.
    void result.finally(()=>{if(pending.get(key)===result)pending.delete(key);}).catch(()=>{});return result;
  }
  window.LabWebAuthn={available,perform};
})();
