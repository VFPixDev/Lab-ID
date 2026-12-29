import {boundedBytes,exclusive} from './security.mjs';
const statuses=new Set(['not_found','valid','lite_valid','invalid','device_mismatch','photo_created']);
// A probe deliberately omits photo_hash: the official API uses a hash in the
// subsequent profile upgrade. Never manufacture it or upgrade during a check.
export async function checkPhotoStatus(s,{fetchImpl=fetch}={}){
  return exclusive(s,'photoBusy',async()=>{
    const started=Date.now(),launch=await s.connection.launch();
    const init=new URLSearchParams(launch.hash.slice(1)).get('WebAppData');
    if(!init)throw Error('missing_id_authorization');
    const r=await fetchImpl('https://ext-api.max.ru/digital-id-verify-photo',{
      method:'POST',redirect:'manual',signal:AbortSignal.timeout(25000),
      headers:{Authorization:'#WebAppData='+init,Origin:'https://digital-id.max.ru',Referer:'https://digital-id.max.ru/','Content-Type':'application/json','User-Agent':s.record.userAgent||'Lab ID'},
      body:JSON.stringify({device_id:s.record.deviceId})
    });
    if(r.status>=300&&r.status<400)throw Error('upstream_redirect_denied');
    let reply;try{reply=JSON.parse((await boundedBytes(r,8*1024*1024)).toString());}catch{throw Error('invalid_upstream_response');}
    const status=statuses.has(reply.status)?reply.status:'unknown';
    s.audit.log('photo.checked',{action:'verify-photo',httpStatus:r.status,status,hasPhoto:typeof reply.photo==='string',elapsedMs:Date.now()-started});
    if(!r.ok&&status!=='invalid')throw Error('photo_check_failed');
    if(status==='unknown')throw Error('invalid_upstream_response');
    return {status,photoAvailable:status==='photo_created'&&typeof reply.photo==='string'&&reply.photo.length>0,
      localPhoto:!!s.record.storage?.device?.['photo::digitalId']};
  });
}
