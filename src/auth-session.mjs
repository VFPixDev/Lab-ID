import {randomBytes} from 'node:crypto';

export async function rotateAuthenticatedSession(s,token,{vault,sessions,setCookie,res,now=Date.now}){
  if(s.closed||s.record.token)throw Error('already_authenticated');
  const oldId=s.id,newId=randomBytes(32).toString('hex');
  const next={...s.record,token,expiresAt:now()+30*24*3600*1000};
  // Do not make a half-saved token visible to concurrent /api/me calls.
  await vault.save(newId,next);
  if(s.closed){await vault.remove(newId);throw Error('login_required');}
  s.id=newId;s.record=next;s.connection.record=next;
  sessions.delete(oldId);sessions.set(newId,s);setCookie(res,newId);
  for(const key of ['pending','pendingPhone','pendingExpires','resendAt','challenge','captcha','qr'])delete s[key];
  try{await vault.remove(oldId);}catch{s.audit.log('auth.cleanup',{code:'vault_read_failed'});}
}
