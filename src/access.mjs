import {randomBytes,createHmac,scrypt,timingSafeEqual} from 'node:crypto';
import {promisify} from 'node:util';
import {readFile,writeFile,rename,mkdir} from 'node:fs/promises';
import {join} from 'node:path';

const derive=promisify(scrypt),lifetime=90*24*3600,renewAfter=30*24*3600;
const options={N:131072,r:8,p:1,maxmem:192*1024*1024};
export function appendCookie(res,value){const previous=res.getHeader('Set-Cookie');res.setHeader('Set-Cookie',[...(previous?Array.isArray(previous)?previous:[previous]:[]),value]);}
export async function configureAccess(directory,password){
  if(typeof password!=='string'||password.length<12||password.length>256)throw Error('access_password_length');
  const salt=randomBytes(32).toString('hex'),hash=(await derive(password,salt,32,options)).toString('hex');
  const record={version:1,salt,hash,secret:randomBytes(32).toString('hex')};
  await mkdir(directory,{recursive:true,mode:0o700});
  const temp=join(directory,`.access-${randomBytes(12).toString('hex')}.tmp`);
  await writeFile(temp,JSON.stringify(record),{flag:'wx',mode:0o600});await rename(temp,join(directory,'.access.json'));
}
export class Access {
  constructor(directory,origin,{enabled=origin.startsWith('https:'),now=Date.now}={}){this.directory=directory;this.enabled=enabled;this.now=now;this.secure=origin.startsWith('https:');this.name=this.secure?'__Host-lab_access':'lab_access';this.busy=0;}
  async config(){
    try{const record=JSON.parse(await readFile(join(this.directory,'.access.json'),'utf8'));
      if(record.version!==1||!['salt','hash','secret'].every(key=>typeof record[key]==='string'&&/^[a-f0-9]{64}$/.test(record[key])))throw Error('access_config_invalid');return record;
    }catch(e){if(e.code==='ENOENT')return null;throw Error('access_config_invalid');}
  }
  signature(value,record){return createHmac('sha256',Buffer.from(record.secret,'hex')).update(value).digest('hex');}
  verify(raw,record){
    if(!record||typeof raw!=='string'||!/^\d{10}\.[a-f0-9]{64}\.[a-f0-9]{64}$/.test(raw))return 0;
    const [expires,nonce,signature]=raw.split('.'),remaining=Number(expires)-Math.floor(this.now()/1000);
    if(remaining<=0||remaining>lifetime||!timingSafeEqual(Buffer.from(signature,'hex'),Buffer.from(this.signature(`${expires}.${nonce}`,record),'hex')))return 0;
    return remaining;
  }
  cookie(res,record){
    const value=`${Math.floor(this.now()/1000)+lifetime}.${randomBytes(32).toString('hex')}`;
    appendCookie(res,`${this.name}=${value}.${this.signature(value,record)}; HttpOnly; SameSite=Lax; Path=/; Max-Age=${lifetime}${this.secure?'; Secure':''}`);
  }
  clear(res){appendCookie(res,`${this.name}=; HttpOnly; SameSite=Lax; Path=/; Max-Age=0${this.secure?'; Secure':''}`);}
  async state(req,res){
    if(!this.enabled)return {configured:true,authorized:true,enabled:false};
    const record=await this.config(),raw=(req.headers.cookie||'').split(';').map(x=>x.trim()).find(x=>x.startsWith(this.name+'='))?.slice(this.name.length+1);
    const remaining=this.verify(raw,record);
    if(remaining&&remaining<renewAfter)this.cookie(res,record);
    return {configured:!!record,authorized:!!remaining,enabled:true};
  }
  async verifyPassword(password){
    const record=await this.config();if(!record)throw Error('access_setup_required');
    if(typeof password!=='string'||!password.length||password.length>256)throw Error('access_denied');
    if(this.busy>=2)throw Error('rate_limited');this.busy++;
    try{const actual=await derive(password,record.salt,32,options);if(!timingSafeEqual(actual,Buffer.from(record.hash,'hex')))throw Error('access_denied');
      // A password rotation during scrypt must also invalidate this attempt.
      if((await this.config())?.secret!==record.secret)throw Error('access_denied');return record;
    }finally{this.busy--;}
  }
  async login(password,res){this.cookie(res,await this.verifyPassword(password));}
}
