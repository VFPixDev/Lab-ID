/* Persist only official ID keys. Values remain opaque and are encrypted by LabCore. */
(()=>{
 const keys=new Set(['photo::digitalId','photo','snapshot::digitalId','onboarding_finished::digitalId','nfc_broadcast_enabled::digitalId','documents_data_urls::digitalId','documents_raw_envelope::digitalId','documents_normalized_fallback::digitalId','documents_data::digitalId','documents_data_url::digitalId','tmp_benefit_consent_hash::digitalId']);
 const seed=window.__labStorageSeed;delete window.__labStorageSeed;
 window.__labInstallStorage=persist=>{
  delete window.__labInstallStorage;
  let local;try{local=window.localStorage;}catch{return;}
  if(!local)return;
  const proto=Object.getPrototypeOf(local),set=proto.setItem,get=proto.getItem,remove=proto.removeItem,clear=proto.clear;
  if(typeof set!=='function'||typeof remove!=='function')return;
  // A fresh, account-scoped native seed replaces only our allowlisted ID keys.
  for(const key of keys){remove.call(local,key);if(seed&&typeof seed[key]==='string')set.call(local,key,seed[key]);}
  const inflight=new Set(),failed=new Map(),versions=new Map();
  function save(key,value){
   const version=(versions.get(key)||0)+1;versions.set(key,version);let request;try{request=Promise.resolve(persist(key,value));}catch{request=Promise.reject(Error('storage_failed'));}
   const work=request.then(()=>{if(versions.get(key)===version)failed.delete(key);},()=>{if(versions.get(key)===version)failed.set(key,value);}).then(()=>{window.__labStorageFailed=failed.size>0;});
   inflight.add(work);work.finally(()=>inflight.delete(work));
  }
  proto.setItem=function(key,value){key=String(key);value=String(value);set.call(this,key,value);if(this===local&&keys.has(key))save(key,value);};
  proto.removeItem=function(key){key=String(key);remove.call(this,key);if(this===local&&keys.has(key))save(key,null);};
  proto.clear=function(){clear.call(this);if(this===local)for(const key of keys)save(key,null);};
  window.__labFlushStorage=async()=>{await Promise.all([...inflight]);for(const key of [...failed.keys()])save(key,get.call(local,key));await Promise.all([...inflight]);if(failed.size)throw Error('storage_failed');};
  window.__labStorageInstalled=true;
 };
})();
