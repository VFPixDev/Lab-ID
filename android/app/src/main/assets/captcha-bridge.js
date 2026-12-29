// Expose only the VK mobile CAPTCHA callbacks in the top-level challenge.
// The host verifies the sender, exact issued URL and attempt lifetime.
(() => {
  'use strict';
  if (window !== window.top || location.origin !== 'https://id.vk.ru' ||
      location.pathname !== '/not_robot_captcha' || !location.search || location.hash) return;

  const send = value => window.labVkResult.postMessage(JSON.stringify(value));
  const close = () => send({action: 'close'});
  window.AndroidBridge = Object.freeze({
    VKCaptchaGetResult(raw) {
      if (typeof raw !== 'string' || raw.length > 32768) return;
      let value;
      try { value = JSON.parse(raw); } catch { return; }
      if (!value || typeof value.token !== 'string' || !value.token || value.token.length > 16384) return;
      send({action: 'result', token: value.token});
    },
    VKCaptchaCloseCaptcha: close,
    VKCaptchaUserClose: close,
    VKCaptchaTokenExpired() { send({action: 'expired'}); }
  });
})();
