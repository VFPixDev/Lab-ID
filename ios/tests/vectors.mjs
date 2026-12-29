import {frame,parseFrame} from '../../src/max-protocol.ts';
import {encode,ExtensionCodec} from '@msgpack/msgpack';
import {writeFile} from 'node:fs/promises';
const vectors=[];
const good=(bytes)=>vectors.push({frame:Buffer.from(bytes).toString('base64'),expected:parseFrame(bytes)});
// MAX map keys are not limited to strings. The Node transport normalizes numeric
// keys; 0.4's native reader instead discarded the entire response (including LOGIN).
const numeric=Uint8Array.from([0x81,0xa8,...Buffer.from('presence'),0x82,0xcc,0x80,0x81,0xa6,...Buffer.from('online'),0xc3,0xd1,0xff,0xdf,0xc2]);
const numericFrame=new Uint8Array(10+numeric.length);numericFrame.set([10,1,0,2,0,19,0,0,0,numeric.length]);numericFrame.set(numeric,10);good(numericFrame);
for(const [i,payload]of [null,true,false,0,127,128,-1,-32,-33,65536,2147483647,-2147483648,2**52,-(2**52),1.25,'Привет 👋',[],{},[true,false,null,42],{token:'synthetic',phone:'+70000000000',nested:[1,'a',{value:123}]}].entries())good(frame(1,i-4,160,payload));
// Inert phone sign-in fixtures shared by the Kotlin and Objective-C decoders.
// No network, signed links or account data are needed to regenerate these.
for (const [cmd, seq, opcode, payload] of [
  [3, 30, 17, {error: 'captcha.validation-failed'}],
  [3, 31, 17, {error: {code: 'captcha.validation-failed'}}],
  [1, 32, 224, {link: 'https://id.vk.ru/not_robot_captcha?sid=synthetic'}],
  [1, 33, 17, {token: 'synthetic-request', codeLength: 6, altActionDuration: 45000}],
  [3, 34, 18, {error: 'auth.code-invalid'}],
  [1, 35, 18, {passwordChallenge: {trackId: 'synthetic-step'}}],
  [3, 36, 115, {error: {code: 'password2fa.wrong'}}],
  [1, 37, 115, {tokenAttrs: {LOGIN: {token: 'synthetic-login'}}}],
]) good(frame(cmd, seq, opcode, payload));
// Literal-only LZ4 block with a valid MessagePack payload.
const body=encode({status:{loginAvailable:true},pollingInterval:3000});const compressed=new Uint8Array(10+2+body.length);compressed.set([10,1,0,20,1,33,1,0,0,2+body.length]);compressed[10]=0xf0;compressed[11]=body.length-15;compressed.set(body,12);good(compressed);
good(new Uint8Array([10,1,0,22,0,160,1,0,0,7,0x3f,0xd9,80,97,1,0,60]));
const ext=new ExtensionCodec();ext.register({type:1,encode:v=>v?.extension?encode(v.extension):null,decode:()=>null});const nested=encode({pollInterval:{extension:3000}},{extensionCodec:ext});const wrapped=new Uint8Array(10+nested.length);wrapped.set([10,1,0,21,1,32,0,0,0,nested.length]);wrapped.set(nested,10);good(wrapped);
for(const bytes of [new Uint8Array(),new Uint8Array([10,1]),new Uint8Array([10,1,0,1,0,6,0,0,0,1]),new Uint8Array([10,1,0,1,0,6,0,0,0,1,0xc1]),new Uint8Array([10,1,0,1,0,6,1,0,0,3,0,0,0])])vectors.push({frame:Buffer.from(bytes).toString('base64'),expected:null});
await writeFile(new URL('./protocol-vectors.json',import.meta.url),JSON.stringify(vectors));
