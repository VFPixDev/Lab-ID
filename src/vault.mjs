import {randomBytes,createHash,createCipheriv,createDecipheriv} from 'node:crypto';
import {mkdir,readFile,writeFile,rename,rm,readdir,access,link} from 'node:fs/promises';
import {join} from 'node:path';
export class Vault {
  constructor(directory){this.directory=directory;this.queue=Promise.resolve();}
  async init(){await mkdir(this.directory,{recursive:true,mode:0o700});const path=join(this.directory,'.vault-key');
    try{this.key=await readFile(path);}catch(e){
      if(e.code!=='ENOENT')throw e;
      // Never silently initialize a second key alongside existing sessions.
      if((await readdir(this.directory)).some(name=>name.endsWith('.vault')))throw Error('missing_vault_key');
      const temp=path+'.'+randomBytes(12).toString('hex')+'.tmp';
      try{
        await writeFile(temp,randomBytes(32),{flag:'wx',mode:0o600,flush:true});
        // Publish only a complete key, without overwriting a concurrent initializer.
        try{await link(temp,path);}catch(err){if(err.code!=='EEXIST')throw err;}
      }finally{await rm(temp,{force:true});}
      this.key=await readFile(path);
    }
    if(this.key.length!==32)throw Error('invalid_vault_key');
  }
  path(id){return join(this.directory,createHash('sha256').update(id).digest('hex')+'.vault');}
  async load(id){await this.queue.catch(()=>{});try{const bytes=await readFile(this.path(id));const decipher=createDecipheriv('aes-256-gcm',this.key,bytes.subarray(0,12));decipher.setAuthTag(bytes.subarray(12,28));const v=JSON.parse(Buffer.concat([decipher.update(bytes.subarray(28)),decipher.final()]).toString());return v.expiresAt>Date.now()?v:null;}catch(e){if(e.code==='ENOENT')return null;throw Error('vault_read_failed');}}
  save(id,value){const snapshot=JSON.stringify(value);const task=this.queue.catch(()=>{}).then(async()=>{
    const target=this.path(id);let exists=true;try{await access(target);}catch(e){if(e.code!=='ENOENT')throw e;exists=false;}
    if(!exists&&(await readdir(this.directory)).filter(x=>x.endsWith('.vault')).length>=512)throw Error('vault_capacity');
    const iv=randomBytes(12),cipher=createCipheriv('aes-256-gcm',this.key,iv);const data=Buffer.concat([cipher.update(snapshot),cipher.final()]);const bytes=Buffer.concat([iv,cipher.getAuthTag(),data]),temp=target+'.'+randomBytes(12).toString('hex')+'.tmp';
    try{await writeFile(temp,bytes,{mode:0o600,flag:'wx',flush:true});await rename(temp,target);}
    catch(error){await rm(temp,{force:true}).catch(()=>{});throw error;}
  });this.queue=task;return task;}
  remove(id){const task=this.queue.catch(()=>{}).then(()=>rm(this.path(id),{force:true}));this.queue=task;return task;}
}
