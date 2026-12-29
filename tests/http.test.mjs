import {test} from 'node:test';
import assert from 'node:assert/strict';
import {spawn} from 'node:child_process';
import {mkdtemp,rm,readdir,readFile} from 'node:fs/promises';
import {join} from 'node:path';
import {tmpdir} from 'node:os';
import {createServer} from 'node:net';
import {get,request} from 'node:http';
import {configureAccess} from '../src/access.mjs';
import {Vault} from '../src/vault.mjs';
test('local server exposes PWA shell, persistent browser identity, and enforces Origin/Host',async()=>{
 const dir=await mkdtemp(join(tmpdir(),'lab-id-http-'));const socket=createServer();await new Promise(r=>socket.listen(0,'127.0.0.1',r));const port=socket.address().port;await new Promise(r=>socket.close(r));const origin=`http://127.0.0.1:${port}`;
 let child,stderr='';const start=()=>{stderr='';child=spawn(process.execPath,['src/server.mjs'],{cwd:new URL('../',import.meta.url),env:{...process.env,PORT:String(port),PUBLIC_ORIGIN:origin,DATA_DIR:dir,AUDIT_DIR:join(dir,'logs')},stdio:['ignore','ignore','pipe']});child.stderr.on('data',data=>{stderr+=data;});};
 const ready=async()=>{for(let i=0;i<400;i++){if(child.exitCode!==null)throw Error('server_exited: '+stderr);try{const r=await fetch(origin+'/health');if(r.ok)return;}catch{}await new Promise(r=>setTimeout(r,50));}throw Error('server_start_timeout: '+stderr);};
 const stop=async()=>{if(child.exitCode!==null)return;await new Promise(resolve=>{child.once('exit',resolve);child.kill('SIGTERM');});};
 try{
  start();await ready();const shell=await fetch(origin+'/');assert.equal(shell.status,200);assert.match(shell.headers.get('content-security-policy'),/frame-ancestors 'none'/);assert.equal(shell.headers.get('x-frame-options'),'DENY');assert.equal(shell.headers.get('cross-origin-resource-policy'),'same-origin');
  const manifest=await(await fetch(origin+'/manifest.webmanifest')).json();assert.equal(manifest.display,'standalone');assert.equal(manifest.name,'Lab ID');
  for(const [path,size] of [...manifest.icons.map(icon=>[icon.src,Number(icon.sizes.split('x')[0])]),['/apple-touch-icon.png',180],['/favicon.png',32]]){
   const response=await fetch(origin+path);assert.equal(response.status,200);assert.match(response.headers.get('content-type'),/image\/png/);
   const bytes=Buffer.from(await response.arrayBuffer());assert.equal(bytes.subarray(0,8).toString('hex'),'89504e470d0a1a0a');assert.equal(bytes.readUInt32BE(16),size);assert.equal(bytes.readUInt32BE(20),size);
  }
  assert.equal((await fetch(origin+'/panel.css')).status,200);assert.equal((await fetch(origin+'/favicon.ico')).status,200);
  const me=await fetch(origin+'/api/me'),cookie=me.headers.get('set-cookie');assert.ok(cookie.includes('HttpOnly'));assert.ok(cookie.includes('SameSite=Lax'));assert.equal((await me.json()).authenticated,false);
  assert.equal((await fetch(origin+'/api/auth/request',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({phone:'+70000000000'})})).status,403);
  const deniedHost=await new Promise((resolve,reject)=>{get(origin+'/api/me',{headers:{Host:'evil.test'}},r=>{r.resume();resolve(r.statusCode);}).on('error',reject);});assert.equal(deniedHost,403);
  const malformed=await new Promise((resolve,reject)=>{get({hostname:'127.0.0.1',port,path:'http://[',headers:{Host:new URL(origin).host}},r=>{r.resume();resolve(r.statusCode);}).on('error',reject);});assert.equal(malformed,400);assert.equal((await fetch(origin+'/health')).status,200);
  assert.equal((await fetch(origin+'/api/me',{headers:{'Sec-Fetch-Site':'cross-site'}})).status,403);
  assert.equal((await fetch(origin+'/upstream/ext-api.max.ru/v3.1/digital-id/security-status',{headers:{'Sec-Fetch-Site':'cross-site'}})).status,403);
  assert.equal((await fetch(origin+'/api/bridge',{method:'POST',headers:{Origin:origin,Cookie:cookie.split(';')[0],'Content-Type':'text/plain'},body:'{}'})).status,400);
  for(let i=0;i<9;i++){const limited=await fetch(origin+'/api/auth/password',{method:'POST',headers:{Origin:origin,Cookie:cookie.split(';')[0],'Content-Type':'application/json'},body:'{"password":"synthetic"}'});assert.equal(limited.status,i<8?400:429);if(i===8)assert.equal(limited.headers.get('retry-after'),'60');}
  assert.equal((await fetch(origin+'/api/logs',{headers:{Cookie:cookie.split(';')[0]}})).status,401);
  const upstreamDenied=await fetch(origin+'/upstream/ext-api.max.ru/v3.1/digital-id/security-status',{headers:{Cookie:cookie.split(';')[0]}});assert.equal(upstreamDenied.status,401);assert.equal((await upstreamDenied.json()).error,'login_required');
  const vaultCount=(await readdir(dir)).filter(x=>x.endsWith('.vault')).length;
  for(const headers of [{},{Cookie:'lab_id='+'0'.repeat(64)}]){const denied=await fetch(origin+'/upstream/ext-api.max.ru/v3.1/digital-id/security-status',{headers});assert.equal(denied.status,401);assert.equal(denied.headers.get('set-cookie'),null);}
  assert.equal((await readdir(dir)).filter(x=>x.endsWith('.vault')).length,vaultCount);
  const webauthn=await fetch(origin+'/api/webauthn/options',{method:'POST',headers:{Origin:origin,Cookie:cookie.split(';')[0],'Content-Type':'application/json'},body:JSON.stringify({operation:'register'})});assert.equal(webauthn.status,401);
  const bound=cookie.split(';')[0];await stop();start();await ready();const restored=await fetch(origin+'/api/me',{headers:{Cookie:bound}});assert.equal(restored.headers.get('set-cookie'),null);assert.equal((await restored.json()).deviceName,'Lab ID');
  const loggedOut=await fetch(origin+'/api/logout',{method:'POST',headers:{Origin:origin,Cookie:bound,'Content-Type':'application/json'},body:'{}'});assert.equal(loggedOut.status,200);assert.match(loggedOut.headers.get('set-cookie'),/Max-Age=0/);
 }finally{await stop();await rm(dir,{recursive:true,force:true});}
});

test('public origin requires device access before MAX sessions, persists across restart and rejects revoked or cross-origin access',async()=>{
 const dir=await mkdtemp(join(tmpdir(),'lab-id-access-http-')),socket=createServer();await new Promise(r=>socket.listen(0,'127.0.0.1',r));const port=socket.address().port;await new Promise(r=>socket.close(r));
 const endpoint=`http://127.0.0.1:${port}`,origin='https://id.example.test',password='synthetic-private-password';let child,output='';
 const start=()=>{child=spawn(process.execPath,['src/server.mjs'],{cwd:new URL('../',import.meta.url),env:{...process.env,PORT:String(port),PUBLIC_ORIGIN:origin,DATA_DIR:dir,AUDIT_DIR:join(dir,'logs')},stdio:['ignore','pipe','pipe']});child.stdout.on('data',x=>{output+=x;});child.stderr.on('data',x=>{output+=x;});};
 const ready=async()=>{for(let i=0;i<400;i++){if(child.exitCode!==null)throw Error('server_exited');try{if((await fetch(endpoint+'/health')).ok)return;}catch{}await new Promise(r=>setTimeout(r,50));}throw Error('timeout');};
 const stop=async()=>{if(!child||child.exitCode!==null)return;await new Promise(r=>{child.once('exit',r);child.kill('SIGTERM');});};
 const call=(path,{body,cookie,headers={}}={})=>new Promise((resolve,reject)=>{
  const req=request(endpoint+path,{method:body?'POST':'GET',headers:{Host:'id.example.test',...body?{'Content-Type':'application/json',Origin:origin}:{},...cookie?{Cookie:cookie}:{},...headers}},res=>{
   const chunks=[];res.on('data',x=>chunks.push(x));res.on('end',()=>{const received=new Headers();for(let i=0;i<res.rawHeaders.length;i+=2)received.append(res.rawHeaders[i],res.rawHeaders[i+1]);resolve(new Response(Buffer.concat(chunks),{status:res.statusCode,headers:received}));});
  });req.on('error',reject);req.end(body?JSON.stringify(body):undefined);
 });
 try{
  start();await ready();assert.equal((await call('/')).status,303);assert.equal((await call('/')).headers.get('location'),'/access');
  assert.equal((await call('/access')).status,200);assert.equal((await call('/access.js')).status,200);assert.equal((await call('/icon-192.png')).status,200);
  const icon=await call('/apple-touch-icon-v4.png');assert.equal(icon.status,200);assert.match(icon.headers.get('content-type'),/image\/png/);assert.equal(icon.headers.get('set-cookie'),null);assert.match(await(await call('/access')).text(),/sizes="180x180" href="\/apple-touch-icon-v4.png"/);
  for(const path of ['/api/me','/api/logs','/upstream/ext-api.max.ru/v3.1/digital-id/security-status']){const r=await call(path);assert.equal(r.status,503);assert.equal((await r.json()).error,'access_setup_required');assert.equal(r.headers.get('set-cookie'),null);}
  assert.equal((await readdir(dir)).filter(x=>x.endsWith('.vault')).length,0);
  await configureAccess(dir,password);
  assert.equal((await call('/downloads/LabID-unsigned.ipa')).status,303);
  assert.equal((await call('/api/auth/qr',{body:{}})).status,401);
  assert.equal((await call('/api/photo/status',{body:{}})).status,401);
  assert.equal((await call('/api/native/photo/start',{body:{}})).status,401);
  assert.equal((await call('/api/native/pair/start',{body:{}})).status,401);
  assert.equal((await call('/native-pair')).status,200);
  assert.equal((await call('/api/native/pair/finish',{body:{ticket:'invalid'}})).status,400);
  assert.equal((await call('/api/native/pair/export',{body:{ticket:'invalid'}})).status,400);
  assert.equal((await call('/api/native/pair/export',{body:{ticket:'invalid'},headers:{Origin:'https://evil.test'}})).status,403);
  assert.equal((await call('/api/access/login',{body:{password},headers:{Origin:'https://evil.test'}})).status,403);
  assert.equal((await call('/api/access/login',{body:{password:'wrong'}})).status,400);
  assert.equal((await call('/api/access/status',{headers:{'Sec-Fetch-Site':'cross-site'}})).status,403);
  const login=await call('/api/access/login',{body:{password}});assert.equal(login.status,200);const gate=login.headers.get('set-cookie').split(';')[0];assert.match(login.headers.get('set-cookie'),/Secure/);
  assert.equal((await call('/',{cookie:gate})).status,200);
  const ipa=await call('/downloads/LabID-unsigned.ipa',{cookie:gate});assert.equal(ipa.status,410);assert.equal(ipa.headers.has('content-disposition'),false);assert.equal((await ipa.json()).error,'download_retired');
  const me=await call('/api/me',{cookie:gate});assert.equal(me.status,200);assert.equal((await me.json()).authenticated,false);const max=me.headers.get('set-cookie').split(';')[0];
  const browser=gate+'; '+max;assert.equal((await call('/api/logs',{cookie:browser})).status,401);
  assert.equal((await call('/api/photo/status',{body:{},cookie:browser})).status,401);
  assert.equal((await call('/api/photo/status',{body:{},cookie:browser,headers:{Origin:'https://evil.test'}})).status,403);
  await stop();start();await ready();assert.equal((await call('/api/me',{cookie:browser})).status,200);
  assert.equal((await call('/api/access/logout',{body:{},cookie:browser})).status,200);
  assert.equal((await call('/api/me',{cookie:max})).status,401);assert.equal((await readdir(dir)).filter(x=>x.endsWith('.vault')).length,1);
  await configureAccess(dir,'rotated-synthetic-password');assert.equal((await call('/api/me',{cookie:browser})).status,401);
  for(let i=0;i<7;i++)assert.equal((await call('/api/access/login',{body:{password}})).status,i<6?400:429);
  // Management uses a synthetic saved MAX record and never connects upstream.
  const vault=new Vault(dir);await vault.init();const id=max.split('=')[1],record=await vault.load(id);
  record.token='synthetic-max-management';record.biometry={credential:{id:'synthetic-binding'},token:'synthetic-id-stored'};record.esiaState='synthetic-state';record.esiaExpiresAt=Date.now()+60000;await vault.save(id,record);
  await stop();start();await ready();const ownerLogin=await call('/api/access/login',{body:{password:'rotated-synthetic-password'}});assert.equal(ownerLogin.status,200);const management=ownerLogin.headers.get('set-cookie').split(';')[0]+'; '+max;
  assert.equal((await call('/api/webauthn/manage',{body:{action:'info'}})).status,401);
  assert.equal((await(await call('/api/webauthn/manage',{cookie:management,body:{action:'info'}})).json()).registered,true);
  assert.equal((await call('/api/native/pair/start',{cookie:management,body:{},headers:{Origin:'https://evil.test'}})).status,403);
  const pair=await(await call('/api/native/pair/start',{cookie:management,body:{}})).json(),ticket=pair.link.split('#')[1];
  const transfer=await call('/api/native/pair/finish',{body:{ticket}});assert.equal(transfer.status,200);assert.match(transfer.headers.get('set-cookie'),new RegExp('lab_id='+id));assert.equal(transfer.headers.get('set-cookie').includes('lab_access'),false);
  assert.equal((await call('/api/native/pair/finish',{body:{ticket}})).status,400);assert.equal((await vault.load(id)).deviceId,record.deviceId);
  const nativePair=await(await call('/api/native/pair/start',{cookie:management,body:{}})).json(),nativeTicket=nativePair.link.split('#')[1];const exported=await call('/api/native/pair/export',{body:{ticket:nativeTicket}});assert.equal(exported.status,200);assert.equal(exported.headers.get('set-cookie'),null);const binding=await exported.json();assert.equal(binding.token,'synthetic-max-management');assert.equal(binding.deviceId,record.deviceId);assert.equal(binding.biometry,undefined);assert.equal(binding.esiaState,undefined);assert.equal((await call('/api/native/pair/export',{body:{ticket:nativeTicket}})).status,400);
  assert.equal((await call('/api/native/callback',{cookie:management,body:{url:'max://max.ru/:current?externalCallback=1&type=4&code=synthetic&state=wrong'}})).status,400);
  assert.equal((await call('/api/webauthn/manage',{cookie:management,body:{action:'replace',password:'incorrect'}})).status,400);assert.equal((await vault.load(id)).biometry.credential.id,'synthetic-binding');
  assert.equal((await call('/api/external/cancel',{cookie:management,body:{}})).status,200);assert.equal((await vault.load(id)).esiaState,undefined);assert.equal((await vault.load(id)).token,'synthetic-max-management');
  assert.equal((await call('/api/webauthn/manage',{cookie:management,body:{action:'remove',password:'rotated-synthetic-password'}})).status,200);assert.equal((await vault.load(id)).biometry,undefined);assert.equal((await vault.load(id)).token,'synthetic-max-management');
  assert.equal(output.includes(password),false);assert.equal(output.includes(gate),false);const logs=await readFile(join(dir,'logs','events.jsonl'),'utf8');assert.match(logs,/access.login.finish/);assert.equal(logs.includes(password),false);assert.equal(logs.includes(gate),false);
 }finally{await stop();await rm(dir,{recursive:true,force:true});}
});
