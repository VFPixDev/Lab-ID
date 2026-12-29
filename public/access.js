history.replaceState(null,'','/access');
const form=document.querySelector('#access-form'),input=document.querySelector('#access-password'),status=document.querySelector('#status'),connected=document.querySelector('#connected'),main=document.querySelector('main');
let busy=false;
const messages={access_denied:'Пароль не подошёл. Попробуйте ещё раз.',access_setup_required:'Доступ ещё не настроен. Задайте пароль на сервере.',rate_limited:'Слишком много попыток. Попробуйте позже.',access_config_invalid:'Не удалось прочитать настройку доступа. Проверьте её на сервере.'};
async function api(path,body){const r=await fetch(path,{method:body?'POST':'GET',headers:body?{'Content-Type':'application/json'}:undefined,body:body?JSON.stringify(body):undefined});const result=await r.json();if(!r.ok)throw Error(result.error||'request_failed');return result;}
function notice(text,error=false){status.textContent=text;status.dataset.tone=error?'error':'neutral';}
async function refresh(){const state=await api('/api/access/status');form.hidden=!state.configured||state.authorized;connected.hidden=!state.authorized;document.querySelector('#access-close').hidden=!state.enabled;
  notice(!state.configured?messages.access_setup_required:state.authorized?'Это устройство подключено.':'Подключите устройство один раз, чтобы открывать ID без повторного ввода пароля.');}
async function action(work){if(busy)return;busy=true;main.setAttribute('aria-busy','true');document.querySelectorAll('button').forEach(x=>x.disabled=true);
  try{await work();}catch(e){notice(messages[e.message]||'Не удалось подключиться. Проверьте сеть и повторите.',true);}finally{busy=false;main.setAttribute('aria-busy','false');document.querySelectorAll('button').forEach(x=>x.disabled=false);}}
form.onsubmit=e=>{e.preventDefault();void action(async()=>{const password=input.value;input.value='';await api('/api/access/login',{password});location.replace('/');});};
document.querySelector('#access-close').onclick=()=>action(async()=>{await api('/api/access/logout',{});await refresh();});
void action(refresh);
if('serviceWorker' in navigator)void navigator.serviceWorker.register('/sw.js').catch(()=>{});
