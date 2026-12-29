import {formatPhone,completePhone} from './phone-format.js';
const status=document.querySelector('#status'),forms=['phone','code','password','captcha','qr'];
const phoneInput=document.querySelector('#phone');
phoneInput.value=formatPhone(phoneInput.value);
phoneInput.addEventListener('input',e=>{
  const raw=phoneInput.value,caret=phoneInput.selectionStart??raw.length;
  let before=raw.slice(0,caret).replace(/\D/g,'').length;
  if(raw.replace(/\D/g,'')&&!/^[78]/.test(raw.replace(/\D/g,'')))before++;
  if(e.inputType==='deleteContentBackward'&&caret<raw.length&&/[^\d]$/.test(raw.slice(0,caret))){
    const all=raw.replace(/\D/g,'');if(before>1){phoneInput.value=formatPhone(all.slice(0,before-1)+all.slice(before));before--;}
    else phoneInput.value=formatPhone(raw);
  }else phoneInput.value=formatPhone(raw);
  let count=0,pos=phoneInput.value.length;
  for(let i=0;i<phoneInput.value.length;i++){if(/\d/.test(phoneInput.value[i]))count++;if(count>=Math.max(1,before)){pos=i+1;break;}}
  if(caret>=raw.length)pos=phoneInput.value.length;
  phoneInput.setSelectionRange(pos,pos);
});
const messages={rate_limited:'Слишком много попыток. Подождите минуту и повторите.',operation_busy:'Предыдущее действие ещё выполняется. Повторите чуть позже.',invalid_phone:'Введи номер MAX с кодом страны, например +7…',invalid_code:'Введи код подтверждения из MAX.',resend_cooldown:'Подожди до окончания таймера.',auth_attempt_expired:'Попытка входа истекла. Запроси новый код.',registration_not_supported:'Этот номер не зарегистрирован в MAX. Создание аккаунта пока не поддерживается.',max_connection_failed:'Не удалось подключиться к MAX. Проверь интернет и повтори.',max_disconnected:'Связь с MAX прервалась. Повтори действие.',max_timeout:'MAX не ответил вовремя. Повтори действие.','captcha.validation-failed':'MAX не принял CAPTCHA. Пройди проверку ещё раз.',phone_auth_origin_not_allowed:'MAX требует CAPTCHA на своём сайте. Выберите «Подтвердить вход в MAX» ниже.',captcha_expired:'CAPTCHA истекла. Запроси новую проверку.',captcha_destination_denied:'Адрес CAPTCHA не поддерживается. Подтвердите вход в MAX.',qr_expired:'QR входа истёк. Запроси новый.',call_out_not_supported:'MAX запросил подтверждение звонком. Этот способ пока не поддерживается; можно войти через QR.'};
function notice(text,tone='neutral'){status.textContent=text;status.dataset.tone=tone;}
let phone='',busy=false,stage='phone',resendAt=0,qrTimer,qrExpires=0,captchaOrigin='',captchaSensors=[];
function show(next){stage=next;document.querySelector('#step-title').textContent=({phone:'Войти в свой ID',code:'Проверить номер',password:'Ещё один шаг',captcha:'Проверка MAX',qr:'Подтвердить вход',done:'Всё готово'})[next]||'Lab ID';for(const name of forms)document.querySelector('#'+name+'-form').hidden=name!==next;document.querySelector('#resume').hidden=next!=='done';document.querySelector('#qr-start').hidden=!['phone','code'].includes(next);if(next!=='qr'){clearTimeout(qrTimer);document.querySelector('#qr-image').removeAttribute('src');const link=document.querySelector('#qr-open');link.removeAttribute('href');link.hidden=true;}if(['code','password'].includes(next))document.querySelector('#'+next).focus({preventScroll:true});if(next!=='captcha'){document.querySelector('#captcha-frame').src='about:blank';captchaOrigin='';captchaSensors=[];}}
async function api(path,body){const r=await fetch(path,{method:body?'POST':'GET',headers:body?{'Content-Type':'application/json'}:undefined,body:body?JSON.stringify(body):undefined});const result=await r.json();if(!r.ok){if(result.error==='access_required')location.replace('/access');throw Error(result.error||'request_failed');}return result;}
function updateButtons(){document.querySelectorAll('button').forEach(x=>x.disabled=busy);const seconds=Math.max(0,Math.ceil((resendAt-Date.now())/1000)),resend=document.querySelector('#resend');resend.disabled=busy||seconds>0;resend.textContent=seconds?`Повторить через ${seconds} с`:'Отправить код повторно';}
async function action(work){if(busy)return;busy=true;document.querySelector('main').setAttribute('aria-busy','true');updateButtons();try{await work();}catch(e){notice(messages[e.message]||'Не удалось завершить действие. Код: '+e.message,'error');if(stage==='captcha')show('phone');}finally{busy=false;document.querySelector('main').setAttribute('aria-busy','false');updateButtons();}}
function authStage(r){show(r.stage);if(r.stage==='done')location.assign('/id');else if(r.stage==='password')notice('Введите пароль двухэтапной защиты MAX.');else if(r.stage==='code'){resendAt=Date.now()+r.retryAfter*1000;document.querySelector('#code').maxLength=r.codeLength;notice('Введите код подтверждения из MAX.');}}
async function requestCode(){const r=await api('/api/auth/request',{phone});if(r.stage==='captcha'){show('captcha');const u=new URL(r.url);captchaOrigin=u.origin;u.searchParams.set('origin',location.origin);u.searchParams.set('variant','block');u.searchParams.set('autofocus','1');u.searchParams.set('lang_id','0');document.querySelector('#captcha-frame').src=u.href;notice('Пройдите CAPTCHA, чтобы получить код.');}else authStage(r);}
function sensors(eventType,data){if(stage!=='captcha'||!captchaOrigin)return;const f=document.querySelector('#captcha-frame'),rect=f.getBoundingClientRect();f.contentWindow.postMessage({type:'vk-sak-sdk',handler:'VKCaptchaListenSensorsWebChanged',params:{eventType,data,coords:{left:rect.left+scrollX,top:rect.top+scrollY}}},captchaOrigin);}
for(const event of ['mouseenter','mouseleave','mousemove'])document.addEventListener(event,e=>{if(e.isTrusted&&captchaSensors.includes('cursor'))sensors('mouseChange',{pageX:e.pageX,pageY:e.pageY});});
document.addEventListener('touchmove',e=>{if(e.isTrusted&&captchaSensors.includes('taps')&&e.touches[0])sensors('touchChange',{pageX:e.touches[0].pageX,pageY:e.touches[0].pageY});},{passive:true});
document.querySelector('#phone-form').onsubmit=e=>{e.preventDefault();void action(async()=>{phone=completePhone(phoneInput.value);await requestCode();});};
document.querySelector('#resend').onclick=()=>action(requestCode);
window.addEventListener('message',e=>{const frame=document.querySelector('#captcha-frame');if(stage!=='captcha'||e.source!==frame.contentWindow||e.origin!==captchaOrigin||e.data?.type!=='vk-sak-sdk')return;
  const m=e.data;if(m.handler==='VKCaptchaGetResult'&&typeof m.params?.token==='string')void action(async()=>authStage(await api('/api/auth/captcha',{token:m.params.token})));
  else if(m.handler==='VKCaptchaCloseCaptcha'||m.handler==='VKCaptchaUserClose'){show('phone');notice('Проверка отменена. Можно повторить вход.');}
  else if(m.handler==='common: error'){show('phone');notice('CAPTCHA не загрузилась. Подтвердите вход в MAX.','error');}
  else if(m.handler==='common: resize'&&Number.isFinite(m.params?.height))frame.style.height=Math.min(700,Math.max(250,m.params.height))+'px';
  else if(m.handler==='VKCaptchaListenSensorsStart'){captchaSensors=Array.isArray(m.params?.bridge_sensors_list)?m.params.bridge_sensors_list.filter(x=>x==='cursor'||x==='taps'):[];sensors('init');}
  else if(m.handler==='VKCaptchaListenSensorsStop')captchaSensors=[];
});
document.querySelector('#captcha-cancel').onclick=()=>{show('phone');notice('Проверка отменена. Можно повторить вход.');};
document.querySelector('#code-form').onsubmit=e=>{e.preventDefault();void action(async()=>{const input=document.querySelector('#code'),code=input.value;input.value='';authStage(await api('/api/auth/code',{code}));});};
document.querySelector('#password-form').onsubmit=e=>{e.preventDefault();void action(async()=>{const input=document.querySelector('#password'),password=input.value;input.value='';authStage(await api('/api/auth/password',{password}));});};
async function pollQr(interval){if(stage!=='qr')return;if(Date.now()>qrExpires){show('phone');notice(messages.qr_expired,'error');return;}try{const r=await api('/api/auth/qr/poll',{});if(r.stage!=='qr'){authStage(r);return;}}catch(e){notice(messages[e.message]||'Не удалось проверить QR. Код: '+e.message,'error');if(e.message==='qr_expired'){show('phone');return;}}qrTimer=setTimeout(()=>pollQr(interval),interval);}
function qrScreen(r){
  show('qr');qrExpires=r.expiresAt;document.querySelector('#qr-image').src=r.image;
  const link=document.querySelector('#qr-open');let url;try{url=new URL(r.link);}catch{}
  const allowed=url?.protocol==='https:'&&url.hostname==='max.ru'&&!url.username&&!url.password&&!url.port&&!url.hash&&/^\/:auth(?:\/|$)/.test(url.pathname);
  link.hidden=!allowed;if(allowed)link.href=url.href;else link.removeAttribute('href');
  notice('Подтвердите вход в MAX. Это вход в Lab ID, не QR цифрового ID.');
  clearTimeout(qrTimer);qrTimer=setTimeout(()=>pollQr(r.pollInterval),r.pollInterval);
}
document.querySelector('#qr-start').onclick=()=>action(async()=>qrScreen(await api('/api/auth/qr',{})));
document.querySelector('#qr-open').onclick=()=>notice('После подтверждения в MAX вернитесь в Lab ID. Если ссылка не открылась — используйте QR.');
document.querySelector('#qr-cancel').onclick=()=>{show('phone');notice('Подтверждение остановлено в Lab ID. Ссылка действует до истечения срока.');};
document.querySelector('#resume').onclick=()=>location.assign('/id');
async function refreshLogin(initial=false){
  try{const r=await api('/api/me');if(r.authenticated){show('done');notice('Открываем цифровой ID…');location.assign('/id');}
    else if(r.login?.stage==='password'&&(initial||stage==='qr'))authStage(r.login);
    else if(r.login?.stage==='qr'&&(initial||stage==='qr'))qrScreen(r.login);
    else if(initial){show('phone');notice('Через ваш аккаунт MAX.');}
  }catch{if(initial)show('phone');notice('Не удалось проверить вход. Повторите после восстановления связи.','error');}
}
void refreshLogin(true);
document.addEventListener('visibilitychange',()=>{if(document.visibilityState==='visible'&&!busy)void refreshLogin();});
setInterval(updateButtons,1000);
if('serviceWorker'in navigator)navigator.serviceWorker.register('/sw.js').catch(()=>{});

