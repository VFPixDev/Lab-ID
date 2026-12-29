import {test} from 'node:test';
import assert from 'node:assert/strict';
import {normalizePhone,captchaUrl,authCodeInfo,captchaEmbeddable,beginPhoneAuth} from '../src/auth-flow.mjs';
test('phone and CAPTCHA inputs are bounded, and CAPTCHA cannot open arbitrary destinations',()=>{
  assert.equal(normalizePhone('8 (900) 000-00-00'),'+79000000000');assert.equal(normalizePhone('+49 123456789'),'+49123456789');assert.throws(()=>normalizePhone('abc'));
  assert.equal(new URL(captchaUrl('https://id.vk.ru/not_robot_captcha?sid=synthetic')).hostname,'id.vk.ru');
  for(const u of ['http://id.vk.ru/captcha','https://id.vk.ru.evil.test/captcha','https://user@id.vk.ru/captcha','https://id.vk.ru:9443/captcha','https://evil.test/captcha'])assert.throws(()=>captchaUrl(u));
});
test('normal phone login requests OTP directly, while a real CAPTCHA demand takes the policy-checked fallback',async()=>{
  const calls=[],s={connection:{async request(opcode){calls.push(opcode);return {token:'synthetic',codeLength:6,altActionDuration:60000};}},audit:{log(){}}};
  const direct=await beginPhoneAuth(s,'+70000000000',{checkCaptcha:()=>{throw Error('must_not_run');},now:()=>1000});assert.equal(direct.stage,'code');assert.deepEqual(calls,[17]);
  const challenge={connection:{async request(opcode){calls.push(opcode);if(opcode===17){const error=Error('synthetic_captcha');error.code='captcha.validation-failed';throw error;}return {link:'https://id.vk.ru/not_robot_captcha?sid=synthetic'};}},audit:{log(){}}};
  calls.length=0;await assert.rejects(()=>beginPhoneAuth(challenge,'+70000000000',{checkCaptcha:async()=>false,now:()=>1000}),/phone_auth_origin_not_allowed/);assert.deepEqual(calls,[17,224]);assert.equal(challenge.captcha,undefined);
  calls.length=0;const result=await beginPhoneAuth(challenge,'+70000000000',{checkCaptcha:async()=>true,now:()=>1000});assert.equal(result.stage,'captcha');assert.deepEqual(calls,[17,224]);assert.equal(challenge.captcha.expires,301000);
});
test('CAPTCHA framing follows the upstream CSP and never treats an unregistered localhost as allowed',()=>{
  const policy='frame-ancestors web.max.ru web-test.oneme.ru *.web-test.oneme.ru';
  assert.equal(captchaEmbeddable(policy,'http://localhost:8787','https://id.vk.ru'),false);assert.equal(captchaEmbeddable(policy,'https://web.max.ru','https://id.vk.ru'),true);
  assert.equal(captchaEmbeddable(policy,'https://web.max.ru.evil.test','https://id.vk.ru'),false);assert.equal(captchaEmbeddable("frame-ancestors 'none'",'https://web.max.ru','https://id.vk.ru'),false);
});
test('code length and cooldown use the upstream result, without accepting an unsupported call-out',()=>{
  assert.deepEqual(authCodeInfo({token:'synthetic',codeLength:5,altActionDuration:45000}),{stage:'code',codeLength:5,retryAfter:45});
  assert.throws(()=>authCodeInfo({token:'synthetic',callOutParams:{trackId:'synthetic'}}),/call_out_not_supported/);assert.throws(()=>authCodeInfo({}),/missing_auth_token/);
});

test('an accepted OTP attempt retires earlier CAPTCHA, QR and password attempts',async()=>{
  const s={challenge:'old',captcha:{},qr:{},connection:{async request(){return {token:'synthetic-otp'};}}};
  await beginPhoneAuth(s,'+70000000000',{checkCaptcha:()=>false});
  assert.equal(s.pending,'synthetic-otp');
  for(const key of ['challenge','captcha','qr'])assert.equal(s[key],undefined);
});
