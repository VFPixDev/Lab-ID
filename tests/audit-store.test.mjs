import {test} from 'node:test';
import assert from 'node:assert/strict';
import {mkdtemp,rm,readFile} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {AuditStore} from '../src/audit-store.mjs';
import {summarize} from '../src/audit.mjs';
test('separate redacted audit history survives recreation, rotates and isolates browser correlations',async()=>{
  const dir=await mkdtemp(join(tmpdir(),'lab-id-audit-'));try{
    const store=new AuditStore(dir,{maxBytes:1000});
    for(let i=0;i<8;i++)store.append({event:'test',correlationId:'synthetic-one',requestId:'synthetic-request',details:summarize({token:'synthetic-private-token',document:{'123456789-private-id':'private-value'},elapsedMs:i})});
    store.append({event:'other',correlationId:'synthetic-two',details:{}});
    const restored=new AuditStore(dir,{maxBytes:1000}),events=await restored.history('synthetic-one');assert.equal(events.length,8);assert.ok(events.every(e=>e.correlationId==='synthetic-one'));
    const bytes=(await readFile(join(dir,'events.jsonl'),'utf8'))+(await readFile(join(dir,'events.jsonl.1'),'utf8'));for(const secret of ['123456789-private-id','private-value','synthetic-private-token'])assert.equal(bytes.includes(secret),false);
  }finally{await rm(dir,{recursive:true,force:true});}
});

test('a failed log write does not interrupt the request or leak the exception',async t=>{
  const {Audit}=await import('../src/audit.mjs');
  const stderr=t.mock.method(process.stderr,'write',()=>true);
  const stdout=t.mock.method(process.stdout,'write',()=>true);
  const audit=new Audit({store:{append(){throw Error('synthetic-private-path');}}});
  for(let i=0;i<2;i++)audit.log('test',{payload:{token:'synthetic-private-token'}});
  assert.equal(stderr.mock.callCount(),1);
  assert.match(stderr.mock.calls[0].arguments[0],/audit.write_failed/);
  assert.doesNotMatch(JSON.stringify([...stderr.mock.calls,...stdout.mock.calls].map(c=>c.arguments)),/synthetic-private/);
  assert.equal(audit.events.length,0);
  const branch=Object.fromEntries(Array.from({length:60},(_,i)=>['private-'+i,'redacted']));
  const tree=Object.fromEntries(Array.from({length:60},(_,i)=>['subtree-'+i,branch]));
  const result=summarize(tree);
  assert.equal(result.truncated,true);
  assert.doesNotMatch(JSON.stringify(result),/private-|subtree-|redacted/);
});
