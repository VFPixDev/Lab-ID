export function normalizePhone(raw){
  let phone=typeof raw==='string'?raw.replace(/[\s()-]/g,''):'';
  if(/^[78]\d{10}$/.test(phone))phone='+7'+phone.slice(1);
  if(!/^\+[1-9]\d{6,14}$/.test(phone))throw Error('invalid_phone');
  return phone;
}
export function captchaUrl(raw){
  const u=new URL(raw);
  const allowed=new Set(['id.vk.ru']);
  if(u.protocol!=='https:'||!allowed.has(u.hostname)||u.username||u.password||u.port||u.hash)throw Error('captcha_destination_denied');
  return u.href;
}
export function authCodeInfo(reply){
  if(typeof reply?.token!=='string'||!reply.token||reply.token.length>8192)throw Error('missing_auth_token');
  if(reply.callOutParams)throw Error('call_out_not_supported');
  const retryAfter=Number.isFinite(reply.altActionDuration)?Math.min(600,Math.max(1,Math.ceil(reply.altActionDuration/1000))):60;
  const codeLength=Number.isInteger(reply.codeLength)&&reply.codeLength>=4&&reply.codeLength<=8?reply.codeLength:6;
  return {stage:'code',retryAfter,codeLength};
}
export async function requestAuthCode(s,phone,type,captchaToken,{now=Date.now}={}){
  const reply=await s.connection.request(17,{phone,type,language:'ru',...captchaToken?{captchaToken}:{}});
  const info=authCodeInfo(reply);s.pending=reply.token;s.pendingPhone=phone;s.pendingExpires=now()+10*60000;s.resendAt=now()+info.retryAfter*1000;
  delete s.challenge;delete s.captcha;delete s.qr;
  return info;
}
export async function beginPhoneAuth(s,phone,{checkCaptcha,now=Date.now}){
  delete s.captcha;
  const type=s.pending&&s.pendingPhone===phone&&s.pendingExpires>now()?'RESEND':'START_AUTH';
  try{return await requestAuthCode(s,phone,type,undefined,{now});}catch(error){if(error.code!=='captcha.validation-failed')throw error;}
  const reply=await s.connection.request(224,{source:'auth',identifier:phone}),url=captchaUrl(reply?.link);
  if(!await checkCaptcha(url)){s.audit.log('captcha.policy',{code:'phone_auth_origin_not_allowed',available:false});throw Error('phone_auth_origin_not_allowed');}
  s.captcha={phone,type,expires:now()+5*60000};return {stage:'captcha',url};
}
export function captchaEmbeddable(csp,origin,targetOrigin){
  const directive=(csp||'').split(';').map(s=>s.trim()).find(s=>/^frame-ancestors\s/i.test(s));if(!directive)return true;
  const current=new URL(origin);
  return directive.split(/\s+/).slice(1).some(source=>{
    if(source==='*')return true;if(source==="'self'")return origin===targetOrigin;if(source==="'none'")return false;
    try{const expected=new URL(source.includes('://')?source:`${new URL(targetOrigin).protocol}//${source}`);const host=expected.hostname;return current.protocol===expected.protocol&&current.port===expected.port&&(host.startsWith('*.')?current.hostname.endsWith(host.slice(1)):current.hostname===host);}catch{return false;}
  });
}
