import {test} from 'node:test';
import assert from 'node:assert/strict';
import {mkdtemp,rm,readFile,writeFile,readdir} from 'node:fs/promises';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {Access,configureAccess} from '../src/access.mjs';

const password='synthetic-access-password';
function response(){const headers=new Map();return {getHeader:key=>headers.get(key),setHeader:(key,value)=>headers.set(key,value),headers};}
test('device access verifies password, expiry, signature, renewal and rotation without touching MAX records',async()=>{
  const directory=await mkdtemp(join(tmpdir(),'lab-access-'));let now=1800000000000;
  try{
    const access=new Access(directory,'https://id.example.test',{now:()=>now}),res=response();
    assert.equal((await access.state({headers:{}},res)).configured,false);
    await assert.rejects(access.login(password,res),/access_setup_required/);
    await assert.rejects(configureAccess(directory,'short'),/access_password_length/);
    await configureAccess(directory,password);await writeFile(join(directory,'synthetic.vault'),'opaque-synthetic-record');
    const raw=await readFile(join(directory,'.access.json'),'utf8');assert.equal(raw.includes(password),false);
    await assert.rejects(access.login('incorrect',res),/access_denied/);
    await access.login(password,res);const cookie=res.headers.get('Set-Cookie')[0];assert.match(cookie,/__Host-lab_access=/);assert.match(cookie,/HttpOnly; SameSite=Lax; Path=\/; Max-Age=7776000; Secure/);
    const req={headers:{cookie:cookie.split(';')[0]}},record=await access.config();
    assert.equal((await access.state(req,response())).authorized,true);
    const token=cookie.split(';')[0].split('=')[1];assert.equal(access.verify(token.slice(0,-1)+(token.endsWith('0')?'1':'0'),record),0);
    assert.equal(access.verify('garbage',record),0);
    now+=61*24*3600*1000;const renewed=response();assert.equal((await access.state(req,renewed)).authorized,true);assert.ok(renewed.headers.get('Set-Cookie'));
    now+=30*24*3600*1000;assert.equal((await access.state(req,response())).authorized,false);
    const afterRestart=new Access(directory,'https://id.example.test',{now:()=>now});assert.equal((await afterRestart.state({headers:{cookie:renewed.headers.get('Set-Cookie')[0].split(';')[0]}},response())).authorized,true);
    await configureAccess(directory,'another-synthetic-password');assert.equal((await afterRestart.state({headers:{cookie:renewed.headers.get('Set-Cookie')[0].split(';')[0]}},response())).authorized,false);
    assert.equal(await readFile(join(directory,'synthetic.vault'),'utf8'),'opaque-synthetic-record');
    await writeFile(join(directory,'.access.json'),'{}');await assert.rejects(access.state(req,response()),/access_config_invalid/);
    assert.equal((await readdir(directory)).some(x=>x.endsWith('.tmp')),false);
  }finally{await rm(directory,{recursive:true,force:true});}
});
