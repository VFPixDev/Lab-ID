export const API_HOSTS=new Set(['ext-api.max.ru','ext-api2.max.ru','ext-service.oneme.ru','digital-id.max.ru','ep.oneme.ru']);
export function apiTarget(host,path){
  if(!API_HOSTS.has(host))throw Error('upstream_host_denied');
  const u=new URL('https://'+host+path);
  if(u.hostname!==host||u.username||u.password||u.port||!u.pathname.startsWith('/')||u.hash)throw Error('upstream_address_denied');
  if(host==='ep.oneme.ru'||host==='ext-service.oneme.ru'||host==='digital-id.max.ru'){
    if(!u.pathname.startsWith('/api/esia/v2/'))throw Error('upstream_path_denied');
  }else if(!/^\/(?:v[234](?:\.\d+)?\/digital-id\/|digital-id-verify-photo$|api\/esia\/v2\/)/.test(u.pathname))throw Error('upstream_path_denied');
  return u;
}
export function assetTarget(path){if(!/^\/(assets\/[^?#]+|bridge\.js|favicon\.png)$/.test(path)||path.includes('..'))throw Error('asset_path_denied');return new URL(path,'https://digital-id.max.ru');}
export function inlineJson(value){return JSON.stringify(value).replace(/</g,'\\u003c').replace(/>/g,'\\u003e').replace(/&/g,'\\u0026').replace(/\u2028/g,'\\u2028').replace(/\u2029/g,'\\u2029');}
