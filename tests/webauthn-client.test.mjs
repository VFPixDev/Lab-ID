import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import vm from 'node:vm';
const source=await readFile(new URL('../public/webauthn.js',import.meta.url),'utf8');
test('duplicate bridge requests share one ceremony, writes use server follow-up and different operations serialize',async()=>{
  let prompts=0;const requests=[],context={atob,btoa,Uint8Array,window:{isSecureContext:true,PublicKeyCredential:true},PublicKeyCredential:{isUserVerifyingPlatformAuthenticatorAvailable:async()=>true},navigator:{credentials:{get:async()=>{
    prompts++;await new Promise(r=>setTimeout(r,5));const bytes=new Uint8Array([0]).buffer;
    return {id:'synthetic-credential',rawId:bytes,type:'public-key',getClientExtensionResults:()=>({}),response:{clientDataJSON:bytes,authenticatorData:bytes,signature:bytes,userHandle:null}};
  }}},fetch:async(path,req)=>{const body=JSON.parse(req.body);requests.push([path,body.operation]);
    return {ok:true,json:async()=>path.endsWith('verify')?{token:'synthetic-token'}:body.operation==='update'?{completed:true,result:{status:'updated'}}:{options:{challenge:'AA',allowCredentials:[]}}};
  }};
  vm.runInNewContext(source,context);const api=context.window.LabWebAuthn;
  const first=api.perform('authenticate'),duplicate=api.perform('authenticate'),write=api.perform('update','synthetic-new-token');assert.equal(first,duplicate);
  assert.equal((await first).token,'synthetic-token');assert.equal((await write).status,'updated');assert.equal(prompts,1);
  assert.deepEqual(requests.map(x=>x[0]),['/api/webauthn/options','/api/webauthn/verify','/api/webauthn/options']);
  await api.perform('authenticate');assert.equal(prompts,2);
});
