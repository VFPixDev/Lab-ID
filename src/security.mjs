import {randomBytes} from 'node:crypto';

export function declaredOrigin(raw){
  const u=new URL(raw);
  if(u.username||u.password||u.pathname!=='/'||u.search||u.hash||!['http:','https:'].includes(u.protocol)||u.protocol==='http:'&&!['localhost','127.0.0.1','[::1]'].includes(u.hostname))throw Error('invalid_origin');
  return u.origin;
}

const idActions=new Set(['security-status','biometry','create-lite-profile','delete-profile','create-esia-link','generate-qr','create-token','authorization','profile','verify-photo','qr','benefits']);
export function idAction(path){if(path==='/digital-id-verify-photo')return 'verify-photo';if(path.startsWith('/api/esia/'))return 'esia_result';const end=path.split('/').at(-1);return idActions.has(end)?end:'id_api';}

export function securityHeaders(res,origin){
  const nonce=randomBytes(18).toString('base64');res.labNonce=nonce;
  for(const [key,value] of Object.entries({
    'Cache-Control':'no-store','X-Content-Type-Options':'nosniff','Referrer-Policy':'no-referrer',
    'X-Frame-Options':'DENY','Cross-Origin-Resource-Policy':'same-origin',
    'Permissions-Policy':'camera=(self), microphone=(), geolocation=(), payment=()',
    'Content-Security-Policy':`default-src 'self'; script-src 'self' 'nonce-${nonce}'; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob: https://*.oneme.ru https://*.max.ru; font-src 'self'; connect-src 'self'; worker-src 'self' blob:; frame-src https://id.vk.ru; frame-ancestors 'none'; object-src 'none'; base-uri 'none'; form-action 'self'`
  }))res.setHeader(key,value);
  if(origin.startsWith('https:'))res.setHeader('Strict-Transport-Security','max-age=31536000');
}

// Limits use the actual peer, never attacker-controlled X-Forwarded-For.
// A bounded table fails closed while all entries are still live.
export class RateLimiter {
  constructor({now=Date.now,maxEntries=2048}={}){this.now=now;this.maxEntries=maxEntries;this.buckets=new Map();}
  take(key,limit,windowMs){
    const now=this.now();let b=this.buckets.get(key);
    if(!b||b.expires<=now){
      for(const [id,item] of this.buckets)if(item.expires<=now)this.buckets.delete(id);
      if(!this.buckets.has(key)&&this.buckets.size>=this.maxEntries)throw Error('rate_limited');
      b={count:0,expires:now+windowMs};this.buckets.set(key,b);
    }
    if(b.count>=limit)throw Error('rate_limited');b.count++;
  }
}

export async function boundedBytes(response,maxBytes){
  const advertised=Number(response.headers.get('content-length'));
  if(Number.isFinite(advertised)&&advertised>maxBytes){await response.body?.cancel();throw Error('upstream_response_too_large');}
  const chunks=[];let bytes=0;const reader=response.body?.getReader();if(!reader)return Buffer.alloc(0);
  try{while(true){const {done,value}=await reader.read();if(done)break;bytes+=value.length;if(bytes>maxBytes){await reader.cancel();throw Error('upstream_response_too_large');}chunks.push(Buffer.from(value));}}finally{reader.releaseLock();}
  return Buffer.concat(chunks,bytes);
}

export function loginQrLink(raw){
  if(typeof raw!=='string'||raw.length>8192)throw Error('unexpected_qr_destination');
  const u=new URL(raw);
  if(u.protocol!=='https:'||u.hostname!=='max.ru'||u.username||u.password||u.port||u.hash||!/^\/:auth(?:\/|$)/.test(u.pathname))throw Error('unexpected_qr_destination');
  return u.href;
}

export function esiaStateFromReply(httpOk,reply){
  const state=reply?.data?.state;
  return httpOk&&reply?.status==='success'&&typeof state==='string'&&state.length>0&&state.length<=2048?state:undefined;
}

export async function exclusive(s,key,work){
  if(s[key])throw Error('operation_busy');s[key]=true;
  try{return await work();}finally{delete s[key];}
}
