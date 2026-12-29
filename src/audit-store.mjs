import {mkdirSync,appendFileSync,statSync,existsSync,renameSync,rmSync} from 'node:fs';
import {readFile} from 'node:fs/promises';
import {join} from 'node:path';
export class AuditStore {
  constructor(directory,{maxBytes=4*1024*1024}={}){this.directory=directory;this.maxBytes=maxBytes;mkdirSync(directory,{recursive:true,mode:0o700});this.path=join(directory,'events.jsonl');}
  append(entry){
    if(existsSync(this.path)&&statSync(this.path).size>=this.maxBytes){
      rmSync(this.path+'.3',{force:true});for(let i=2;i>=1;i--)if(existsSync(this.path+'.'+i))renameSync(this.path+'.'+i,this.path+'.'+(i+1));renameSync(this.path,this.path+'.1');
    }
    appendFileSync(this.path,JSON.stringify(entry)+'\n',{mode:0o600});
  }
  async history(correlationId){
    const entries=[];for(const suffix of ['.3','.2','.1','']){
      let contents;try{contents=await readFile(this.path+suffix,'utf8');}catch(e){if(e.code==='ENOENT')continue;throw e;}
      for(const line of contents.split('\n'))try{const event=JSON.parse(line);if(event.correlationId===correlationId)entries.push(event);}catch{}
    }
    return entries.slice(-2000);
  }
}
