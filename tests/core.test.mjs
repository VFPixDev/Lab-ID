import {test} from 'node:test';
import assert from 'node:assert/strict';
import {mkdtemp,readFile,readdir,rm} from 'node:fs/promises';
import {join} from 'node:path';
import {tmpdir} from 'node:os';
import {Vault} from '../src/vault.mjs';
import {summarize} from '../src/audit.mjs';
import {apiTarget,assetTarget,inlineJson} from '../src/proxy-policy.mjs';
import {frame,parseFrame} from '../src/max-protocol.ts';
import {callbackUrl,callbackLaunch,launchGosuslugiError} from '../src/max-callback.ts';
test('vault preserves session/device and isolates browsers, encrypts bytes and serializes logout',async()=>{const dir=await mkdtemp(join(tmpdir(),'lab-id-vault-'));try{const v=new Vault(dir);await v.init();const session={token:'synthetic-private-token',deviceId:'same-browser',expiresAt:Date.now()+60000};await v.save('browser-one',session);const fresh=new Vault(dir);await fresh.init();assert.deepEqual(await fresh.load('browser-one'),session);assert.equal(await fresh.load('browser-two'),null);const names=(await readdir(dir)).filter(n=>n.endsWith('.vault'));const bytes=await readFile(join(dir,names[0]));assert.equal(bytes.includes(Buffer.from(session.token)),false);await Promise.all([v.save('browser-one',session),v.remove('browser-one')]);assert.equal(await v.load('browser-one'),null);await v.save('browser-one',{...session,expiresAt:1});assert.equal(await v.load('browser-one'),null);}finally{await rm(dir,{recursive:true,force:true});}});
test('logs do not retain credentials, OTPs, signed links or document values',()=>{const secrets=['secret-password','synthetic-private-token','123456','https://max.ru/?code=private-secret','full-name-private','010101'];const report=JSON.stringify(summarize({password:secrets[0],token:secrets[1],code:secrets[2],url:secrets[3],document:{fullName:secrets[4],number:secrets[5]},status:'failed',error:{code:'ERROR_PHONE_MISMATCH'}}));for(const secret of secrets)assert.equal(report.includes(secret),false);assert.match(report,/ERROR_PHONE_MISMATCH/);});
test('fixed upstream destinations exclude redirects, ESIA login and arbitrary hosts',()=>{assert.equal(apiTarget('ext-api.max.ru','/v3.1/digital-id/security-status').hostname,'ext-api.max.ru');assert.equal(apiTarget('ep.oneme.ru','/api/esia/v2/esia_result/synthetic?key=synthetic').protocol,'https:');for(const [host,path]of [['evil.test','/v2/digital-id/a'],['ext-api.max.ru','@evil.test/a'],['ep.oneme.ru','/login'],['ext-api.max.ru','/v2/digital-id/../../private'],['esia.gosuslugi.ru','/login']])assert.throws(()=>apiTarget(host,path));assert.throws(()=>assetTarget('/assets/../private'));assert.throws(()=>assetTarget('//evil.test'));assert.equal(inlineJson('</script>').includes('</script>'),false);});
test('MAX framing round-trips payloads and rejects incomplete wire data',()=>{const p=parseFrame(frame(0,7,17,{phone:'+70000000000',type:'START_AUTH'}));assert.equal(p.opcode,17);assert.equal(p.seq,7);assert.equal(p.payload.type,'START_AUTH');assert.throws(()=>parseFrame(new Uint8Array([10,0])));assert.throws(()=>parseFrame(frame(0,1,6,{}).slice(0,-1)));});
test('ESIA business errors are read from returned and signed start parameters',()=>{const launch=callbackLaunch({data:{botId:8250447,startParam:'ERROR_PHONE_MISMATCH'}});assert.equal(launchGosuslugiError('hash=synthetic&auth_date=1',launch.startParam),'ERROR_PHONE_MISMATCH');assert.equal(launchGosuslugiError('start_param=ERROR_PHONE_MISMATCH'),'ERROR_PHONE_MISMATCH');assert.equal(launchGosuslugiError('start_param=unknown'),undefined);assert.throws(()=>callbackUrl('https://evil.test/?externalCallback=1&type=4&code=x&state=y'));});

test('vault refuses a missing key on a populated volume, with ordered loads and concurrent initialization',async()=>{
  const dir=await mkdtemp(join(tmpdir(),'lab-id-key-'));
  try{
    const one=new Vault(dir),two=new Vault(dir);
    await Promise.all([one.init(),two.init()]);
    const value={token:'synthetic',deviceId:'unchanged',expiresAt:Date.now()+60000};
    const save=one.save('browser',value);
    assert.deepEqual(await one.load('browser'),value);
    await save;
    assert.deepEqual(await two.load('browser'),value);
    await rm(join(dir,'.vault-key'));
    await assert.rejects(new Vault(dir).init(),/missing_vault_key/);
    assert.equal((await readdir(dir)).includes('.vault-key'),false);
    assert.deepEqual(await one.load('browser'),value);
    const remove=one.remove('browser');
    assert.equal(await one.load('browser'),null);
    await remove;
  }finally{await rm(dir,{recursive:true,force:true});}
});

test('manual callbacks reject duplicate parameters and fragments and photo endpoints match exactly',()=>{
  const base='https://max.ru/:current?externalCallback=1&type=4&code=synthetic-code&state=synthetic-state';
  assert.equal(callbackUrl(base),base);
  for(const suffix of ['&state=other','&code=second','&externalCallback=1','&type=4','#fragment']){
    assert.throws(()=>callbackUrl(base+suffix),/invalid_callback/);
  }
  assert.throws(()=>apiTarget('ext-api.max.ru','/digital-id-verify-photo-extra'),/upstream_path_denied/);
  assert.equal(apiTarget('ext-api.max.ru','/digital-id-verify-photo').pathname,'/digital-id-verify-photo');
});
