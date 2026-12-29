import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {runInNewContext} from 'node:vm';

const script = readFileSync(new URL('../app/src/main/assets/captcha-bridge.js', import.meta.url), 'utf8');
const challenge = 'https://id.vk.ru/not_robot_captcha?sid=synthetic';

function page(url = challenge, top = true) {
  const messages = [];
  const window = {labVkResult: {postMessage: raw => messages.push(JSON.parse(raw))}};
  window.top = top ? window : {};
  runInNewContext(script, {window, location: new URL(url)});
  return {bridge: window.AndroidBridge, messages};
}

test('VK callbacks exist only on the matching top-level page', () => {
  assert.equal(page(challenge, false).bridge, undefined);
  for (const url of [challenge.replace('https:', 'http:'), challenge.replace('.ru/', '.ru.example/'),
      challenge.replace('.ru/', '.ru:444/'), challenge.replace('captcha?', 'captcha/sub?'),
      challenge.split('?')[0], challenge + '#other']) {
    assert.equal(page(url).bridge, undefined);
  }
});

test('the mobile result callback forwards only the token', () => {
  const {bridge, messages} = page();
  assert.ok(Object.isFrozen(bridge));
  for (const invalid of [null, 'not json', 'null', '{}', '[]', '{"token":3}', '{"token":""}',
      JSON.stringify({token: 'x'.repeat(16385)}), 'x'.repeat(32769)]) {
    bridge.VKCaptchaGetResult(invalid);
  }
  assert.deepEqual(messages, []);
  bridge.VKCaptchaGetResult(JSON.stringify({token: 'synthetic', requestId: 'ignored', action: 'ignored'}));
  assert.deepEqual(messages, [{action: 'result', token: 'synthetic'}]);
});

test('cancellation and expiry never forward a challenge answer', () => {
  const {bridge, messages} = page();
  bridge.VKCaptchaUserClose();
  bridge.VKCaptchaCloseCaptcha();
  bridge.VKCaptchaTokenExpired();
  assert.deepEqual(messages, [{action: 'close'}, {action: 'close'}, {action: 'expired'}]);
});
