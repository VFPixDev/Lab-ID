// Result-service origins declared by the official digital-ID page's connect-src.
const origins=new Set(['digital-id.max.ru','ext-service.oneme.ru','ext-api.max.ru','ext-api2.max.ru','ep.oneme.ru']);
export function esiaDataInfo(raw:unknown):{host:string;family:string;relative:boolean} {
 if(typeof raw!=='string')return {host:'unknown',family:'missing',relative:false};
 try{const u=new URL(raw,'https://digital-id.max.ru');return {host:u.hostname.slice(0,120),family:/^\/api\/esia\/v[12]\//.test(u.pathname)?'esia_result':'other',relative:raw.startsWith('/')};}catch{return {host:'unknown',family:'invalid',relative:false};}
}
export function esiaDataUrl(raw:unknown):string {
 if(typeof raw!=='string'||raw.length>10000)throw Error('invalid_type');
 // Relative URLs in the official page resolve against digital-id.max.ru.
 const u=new URL(raw.replace(/^([^?#]*\/api\/esia\/)v1\//,'$1v2/'),'https://digital-id.max.ru');
 if(u.protocol!=='https:'||!origins.has(u.hostname)||u.username||u.password||u.port||u.hash)throw Error('unexpected_origin');
 if(!u.pathname.startsWith('/api/esia/v2/'))throw Error('unexpected_path');
 return u.href;
}
