/* Native transport adapter for the unmodified official bridge.js. */
(()=>{
  const hosts=new Set(['ext-api.max.ru','ext-api2.max.ru','ext-service.oneme.ru','ep.oneme.ru','digital-id.max.ru']);
  function route(value){const raw=typeof value==='string'?value:value.url,u=new URL(raw,location.origin);if(u.origin===location.origin&&u.pathname.startsWith('/api/esia/'))return '/upstream/digital-id.max.ru'+u.pathname.replace('/api/esia/v1/','/api/esia/v2/')+u.search;return u.protocol==='https:'&&hosts.has(u.hostname)?'/upstream/'+u.hostname+u.pathname.replace('/api/esia/v1/','/api/esia/v2/')+u.search:value;}
  const originalFetch=window.fetch.bind(window);
  const photoLink='gosuslugi://trustedphoto/create',installGu='https://www.gosuslugi.ru/help/mobile';
  const nativeMode=window.__LAB_CONFIG?.nativeMode===true;let nativePhotoReady=false;
  function nativeExternal(url){return 'labid://external#'+btoa(url).replace(/\+/g,'-').replace(/\//g,'_').replace(/=+$/,'');}
  const started=Date.now();let externalNavigation=false,externalUrl=null,externalUi=null,photoNavigation=false,photoCancelled=false,backVisible=false,backButton=null,esiaPending=window.__LAB_CONFIG?.esiaPending===true;
  const photoWaitKey='lab-photo-wait';let photoCheckBusy=false,photoMessage='';
  function photoWait(value){try{if(value)sessionStorage.setItem(photoWaitKey,'1');else sessionStorage.removeItem(photoWaitKey);}catch{}}
  try{if(sessionStorage.getItem(photoWaitKey)==='1'){photoNavigation=true;externalUrl=photoLink;externalNavigation=true;}}catch{}
  function navigationEvent(event,code){void originalFetch('/api/client-event',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({event,code,elapsedMs:Date.now()-started}),keepalive:true}).catch(()=>{});}
  window.fetch=async(input,options)=>{const target=route(input),response=await originalFetch(input instanceof Request&&target!==input?new Request(target,input):target,options);
    if(response.status===401&&String(target).startsWith('/upstream/')){try{if((await response.clone().json()).error==='access_required')location.replace('/access');}catch{}}
    return response;
  };
  const open=XMLHttpRequest.prototype.open;XMLHttpRequest.prototype.open=function(method,url,...args){return open.call(this,method,route(String(url)),...args);};
  // The official bridge logs storage responses to console. Do not leak PIN salt,
  // protected tokens or document values through those third-party debug messages.
  for(const method of ['log','warn','error','debug','info']){const old=console[method].bind(console);console[method]=(...args)=>old('[Lab ID]',...args.map(x=>x instanceof Error?{type:x.name}:typeof x==='string'?{type:'string',length:x.length}:x&&typeof x==='object'?{type:'object',fieldCount:Object.keys(x).length}:typeof x));}
  async function api(path,body){const r=await originalFetch(path,{method:body===undefined?'GET':'POST',...body===undefined?{}:{headers:{'Content-Type':'application/json'},body:JSON.stringify(body)}});const result=await r.json();if(!r.ok){if(result.error==='access_required')location.replace('/access');throw Error(result.error||'request_failed');}return result;}
  function answer(type,args,result){if(args.requestId)window.WebApp?.receiveEvent(type,{requestId:args.requestId,...result});}
  async function biometry(type,args){
    const available=await window.LabWebAuthn.available();
    if(type==='WebAppBiometryGetInfo')return api('/api/bridge',{type,args:{...args,webAuthnAvailable:available}});
    if(!available)return {error:{code:'client.unsupported_method.unsupported_method'}};
    try{
      if(type==='WebAppBiometryRequestAccess'){
        const info=await api('/api/bridge',{type:'WebAppBiometryGetInfo',args:{webAuthnAvailable:available}});
        return info.accessGranted?info:window.LabWebAuthn.perform('register');
      }
      if(type==='WebAppBiometryUpdateToken')return await window.LabWebAuthn.perform('update',args.token);
      if(type==='WebAppBiometryRequestAuth')return await window.LabWebAuthn.perform('authenticate');
      return {error:{code:'client.unsupported_method.unsupported_method'}};
    }catch{
      const codes={WebAppBiometryRequestAccess:'client.biometry_request_access.permission_denied',WebAppBiometryUpdateToken:'client.biometry_update_token.permission_denied',WebAppBiometryRequestAuth:'client.biometry_request_auth.permission_denied'};
      return {error:{code:codes[type]||'client.unsupported_method.unsupported_method'}};
    }
  }
  function showExternal(){
    if(!externalUi)return;
    externalUi.block.hidden=!externalUrl&&!esiaPending;externalUi.section.hidden=!externalUrl;
    if(externalUrl)externalUi.link.href=externalUrl;else externalUi.link.removeAttribute('href');
    if(nativeMode&&externalUrl){if(photoNavigation){if(nativePhotoReady)externalUi.link.href='labid://photo';else externalUi.link.removeAttribute('href');}else externalUi.link.href=nativeExternal(externalUrl);}
    externalUi.form.hidden=photoNavigation||!esiaPending;externalUi.photoReturn.hidden=!photoNavigation;externalUi.install.hidden=!photoNavigation;
    externalUi.title.textContent=photoNavigation?'Фото в Госуслугах':'Возврат из Госуслуг';
    externalUi.link.target=photoNavigation?'_self':'_blank';
    const hostname=externalUrl?new URL(externalUrl).hostname:'';externalUi.link.textContent=photoNavigation?'Открыть приложение Госуслуги':hostname==='gosuslugi.ru'||hostname.endsWith('.gosuslugi.ru')?'Открыть Госуслуги в браузере':'Открыть страницу в браузере';
    externalUi.hint.textContent=photoNavigation?'Сделайте фото в приложении Госуслуги, затем вернитесь в Lab ID.':'Откроется отдельная вкладка. Ссылку возврата нужно скопировать вручную.';
    externalUi.status.dataset.tone='neutral';externalUi.status.textContent=photoNavigation?(photoMessage||'После создания фото вернитесь сюда и проверьте его передачу в MAX. Наличие ID в Госуслугах ещё не означает, что фото доступно Lab ID.'):'Войдите в браузере. Затем скопируйте адрес страницы MAX и вернитесь сюда.';
  }
  function external(raw){
    // This exact link is supplied by the original ID createPhoto flow. Never
    // allow arbitrary custom schemes, query parameters or nested return URLs.
    if(raw===photoLink){photoMessage='';photoWait(true);photoCancelled=false;photoNavigation=true;externalUrl=photoLink;externalNavigation=true;navigationEvent('external_ready');navigationEvent('external_app_attempt');
      // The original bridge call is synchronous with the photo button tap.
      // Dispatch the app link now, while Safari still has user activation.
      if(nativeMode){nativePhotoReady=false;photoMessage='Готовим возврат в приложение…';void api('/api/native/photo/start',{}).then(()=>{nativePhotoReady=true;photoMessage='Откройте Госуслуги. После подтверждения фото Lab ID сможет принять ссылку завершения.';showExternal();}).catch(()=>{photoMessage='Не удалось подготовить возврат. Повторите создание фото из ID.';showExternal();});}
      else try{location.assign(photoLink);}catch{}
      showExternal();if(externalUi&&!externalUi.dialog.open)externalUi.dialog.showModal();return;
    }
    const u=new URL(raw);if(u.protocol!=='https:'||u.username||u.password||u.port||!(u.hostname==='max.ru'||u.hostname==='gosuslugi.ru'||u.hostname.endsWith('.gosuslugi.ru')||u.hostname==='ext-service.oneme.ru'))throw Error('external_link_denied');
    if(photoCancelled&&u.href===installGu)return;
    // The official two-second fallback opens its install page when no blur is
    // observed. Keep the actionable app link and a separate install fallback.
    if(photoNavigation&&u.href===installGu){navigationEvent('external_app_fallback');showExternal();return;}
    photoNavigation=false;externalUrl=u.href;externalNavigation=true;navigationEvent('external_ready');showExternal();if(externalUi&&!externalUi.dialog.open)externalUi.dialog.showModal();
    if(externalUi)void externalUi.refresh();
  }
  window.WebViewHandler={postEvent(type,raw){let args;try{args=JSON.parse(raw||'{}');}catch{return;}
    // Official connect-documents sends openLink() after async API work, then
    // close(). Keep the PWA and use a real user-clicked _blank link so popup
    // blocking cannot swallow the external page or replace the PWA.
    if(type==='WebAppOpenLink'||type==='WebAppOpenMaxLink'){try{external(args.url);}catch{navigationEvent('external_denied','external_link_denied');answer(type,args,{error:{code:'client.open_link.not_supported'}});}return;}
    if(type==='WebAppClose'){if(externalNavigation){navigationEvent('close_deferred');return;}navigationEvent('miniapp_close');location.assign('/');return;}
    if(type==='WebAppSetupBackButton'){backVisible=args.isVisible===true;if(backButton)backButton.hidden=!backVisible;return;}
    if(type==='WebAppReady')return;
    if(type==='WebAppGetViewportSize'){const frame=document.querySelector?.('#app');answer(type,args,{width:frame?.clientWidth||innerWidth,height:frame?.clientHeight||innerHeight});return;}
    if(type.startsWith('WebAppBiometry')){biometry(type,args).then(result=>answer(type,args,result)).catch(()=>answer(type,args,{error:{code:'client.unsupported_method.unsupported_method'}}));return;}
    if(type==='WebAppSetupScreenCaptureBehavior'){answer(type,args,{error:{code:'client.unsupported_method.unsupported_method'}});return;}
    api('/api/bridge',{type,args}).then(result=>answer(type,args,result)).catch(()=>answer(type,args,{error:{code:'client.unsupported_method.unsupported_method'}}));
  }};
  if('serviceWorker'in navigator)navigator.serviceWorker.register('/sw.js').catch(()=>{});
  document.addEventListener('DOMContentLoaded',()=>{
    const host=document.createElement('div');host.id='lab-controls';document.body.append(host);const shadow=host.attachShadow({mode:'open'});
    shadow.innerHTML=`
      <link rel="stylesheet" href="/panel.css">
      <nav class="dock" aria-label="Навигация Lab ID">
        <button id="back" type="button" aria-label="Назад" hidden><svg aria-hidden="true" viewBox="0 0 24 24"><path d="m14 5-7 7 7 7"/></svg></button>
        <button id="menu" aria-label="Открыть меню Lab ID" title="Меню Lab ID"><img src="/icon.svg" alt="" width="38" height="38"></button>
      </nav>
      <dialog aria-labelledby="lab-title">
        <header class="panel-head">
          <img src="/icon.svg" alt="" width="42" height="42">
          <div><h2 id="lab-title">Lab ID</h2><p class="subtitle">Личный клиент MAX</p></div>
          <button id="close" type="button" aria-label="Закрыть меню" autofocus><svg aria-hidden="true" viewBox="0 0 24 24"><path d="m6 6 12 12M18 6 6 18"/></svg></button>
        </header>
        <div class="panel-body">
          <div class="device"><span>Устройство</span><strong>Lab ID</strong></div>
          <section id="native-transfer"><button id="native-pair" class="utility" type="button">Перенести вход в приложение</button><p id="native-status" class="hint" role="status"></p><a id="native-open" class="external-link" hidden>Открыть приложение Lab ID</a></section>
          <button id="photo-check" class="utility" type="button">Проверить фото ID</button>
          <section id="return-block" class="return-block" aria-labelledby="return-title" hidden>
            <h3 id="return-title">Возврат из Госуслуг</h3>
            <p id="status" role="status" aria-live="polite">После входа скопируйте адрес страницы MAX и вставьте его сюда.</p>
            <section id="external-section" hidden>
              <a id="external-link" class="external-link" target="_blank" rel="noopener noreferrer" referrerpolicy="no-referrer">Открыть страницу в браузере</a>
              <p id="external-hint" class="hint">Откроется отдельная вкладка. Ссылку возврата нужно скопировать вручную.</p>
              <button id="photo-return" class="utility" type="button" hidden>Я вернулся — проверить фото</button>
              <a id="install-gu" class="utility" href="https://www.gosuslugi.ru/help/mobile" target="_blank" rel="noopener noreferrer" referrerpolicy="no-referrer" hidden>Установить Госуслуги</a>
            </section>
            <form hidden>
              <label for="return-link">Ссылка со страницы MAX</label>
              <input id="return-link" type="password" autocomplete="off" autocapitalize="off" spellcheck="false" placeholder="Вставьте ссылку возврата" required>
              <button class="submit">Завершить возврат</button>
            </form>
            <button id="external-cancel" class="utility" type="button">Отменить ожидание</button>
          </section>
          <section class="key-block" aria-labelledby="key-title">
            <h3 id="key-title">Passkey</h3>
            <p id="key-info">Проверяем привязку…</p>
            <div class="key-actions">
              <button id="key-check" class="utility" type="button">Проверить ключ</button>
              <button id="key-replace" class="utility" type="button">Создать заново</button>
              <button id="key-remove" class="utility danger" type="button">Удалить привязку</button>
            </div>
            <form id="key-form" hidden>
              <label for="owner-password">Пароль Lab ID</label>
              <input id="owner-password" type="password" name="password" autocomplete="current-password" maxlength="256" required>
              <p id="key-effect" class="hint"></p>
              <button class="submit" type="submit">Подтвердить</button>
              <button id="key-cancel" class="utility" type="button">Отмена</button>
            </form>
            <p id="key-status" class="hint" role="status" aria-live="polite"></p>
          </section>
          <footer class="panel-footer">
            <button id="access-lock" class="utility" type="button">Заблокировать Lab ID</button>
            <p class="footer-hint">При следующем открытии потребуется пароль Lab ID.</p>
            <a class="utility" href="/api/logs" download="lab-id-report.json"><svg aria-hidden="true" viewBox="0 0 24 24"><path d="M12 3v12m-4-4 4 4 4-4M4 16v5h16v-5"/></svg>Скачать отчёт<svg class="arrow" aria-hidden="true" viewBox="0 0 24 24"><path d="m9 5 7 7-7 7"/></svg></a>
            <button id="logout" class="utility danger" type="button"><svg aria-hidden="true" viewBox="0 0 24 24"><path d="M9 4H4v16h5m4-13 5 5-5 5m-5-5h12"/></svg>Выйти из Lab ID</button>
          </footer>
        </div>
      </dialog>`;
    const dialog=shadow.querySelector('dialog'),status=shadow.querySelector('#status');if(window.__LAB_CONFIG?.guError){status.dataset.tone='error';status.textContent=window.__LAB_CONFIG.guError==='ERROR_PHONE_MISMATCH'?'Номера в MAX и на Госуслугах не совпадают. Привязка не завершена.':'Результат Госуслуг: '+window.__LAB_CONFIG.guError;}
    backButton=shadow.querySelector('#back');backButton.hidden=!backVisible;
    backButton.onclick=()=>{if(backVisible){navigationEvent('internal_back');window.WebApp?.receiveEvent('WebAppBackButtonPressed',{});}};
    function syncLayout(){
      const height=window.visualViewport?.height||innerHeight;document.documentElement?.style.setProperty('--lab-viewport-height',height+'px');
      document.documentElement?.style.setProperty('--lab-keyboard-offset',Math.max(0,innerHeight-height-(window.visualViewport?.offsetTop||0))+'px');
      const page=document.querySelector?.('#app [class*="_page_"]');
      if(page&&window.getComputedStyle){const color=window.getComputedStyle(page).backgroundColor;if(color&&color!=='rgba(0, 0, 0, 0)'){document.documentElement.style.setProperty('--lab-surface',color);document.querySelector('meta[name="theme-color"]')?.setAttribute('content',color);}}
    }
    syncLayout();if(window.addEventListener){window.addEventListener('resize',syncLayout);window.visualViewport?.addEventListener('resize',syncLayout);}
    if(window.MutationObserver){const app=document.querySelector('#app');if(app){let scheduled=false;new MutationObserver(()=>{if(!scheduled){scheduled=true;requestAnimationFrame(()=>{scheduled=false;syncLayout();});}}).observe(app,{childList:true,subtree:true,attributes:true,attributeFilter:['class']});}}
    externalUi={dialog,status,block:shadow.querySelector('#return-block'),section:shadow.querySelector('#external-section'),link:shadow.querySelector('#external-link'),hint:shadow.querySelector('#external-hint'),title:shadow.querySelector('#return-title'),form:shadow.querySelector('form'),photoReturn:shadow.querySelector('#photo-return'),install:shadow.querySelector('#install-gu'),refresh:refreshMenu};
    shadow.querySelector('#native-transfer').hidden=nativeMode;
    shadow.querySelector('#native-pair').onclick=async()=>{const button=shadow.querySelector('#native-pair'),link=shadow.querySelector('#native-open'),message=shadow.querySelector('#native-status');button.disabled=true;link.hidden=true;try{const r=await api('/api/native/pair/start',{});if(!/^labid:\/\/pair#[a-f0-9]{64}$/.test(r.link))throw Error('invalid_pair');link.href=r.link;link.hidden=false;message.textContent='Ссылка действует 5 минут. Перенос доступен в старых версиях приложения с поддержкой этой функции. Открывайте ссылку только на своём устройстве.';}catch{message.textContent='Не удалось подготовить перенос. Повторите.';}finally{button.disabled=false;}};
    externalUi.link.onclick=()=>{navigationEvent(photoNavigation?'external_app_attempt':'external_open');status.textContent=photoNavigation?'После создания фото вернитесь и обновите ID.':'Скопируйте адрес страницы MAX после входа и вставьте его ниже.';};
    externalUi.photoReturn.onclick=async()=>{
      if(photoCheckBusy)return;photoCheckBusy=true;externalUi.photoReturn.disabled=true;photoMessage='Проверяем фото в MAX…';showExternal();
      try{
        const result=await api('/api/photo/status',{});
        if(result.photoAvailable||result.status==='valid'&&result.localPhoto){photoWait(false);photoMessage='Фото доступно. Открываем официальный ID…';showExternal();location.assign('/id');return;}
        photoMessage=({lite_valid:'MAX пока отдаёт ID без фото. Фото из Госуслуг не поступило в Lab ID. Повторное создание ID удалит старый — не выбирайте его для проверки.',not_found:'MAX не нашёл профиль для этой сессии. Существующий ID оставлен без изменений.',device_mismatch:'MAX сообщает о привязке ID к другому устройству. Пересоздание здесь не выполняется.',invalid:'MAX сообщает, что профиль недействителен. Сохранённый вход оставлен.',valid:'MAX подтверждает профиль с фото, но на устройстве Lab ID нет его локальной копии. Перезагрузка её не восстановит.',photo_created:'MAX сообщает о созданном фото, но не передал его данные. Повторите проверку позже.'})[result.status];
      }catch{photoMessage='Не удалось проверить фото. Повторите позже; сохранённый ID и вход оставлены.';}
      finally{photoCheckBusy=false;externalUi.photoReturn.disabled=false;showExternal();}
    };
    shadow.querySelector('#photo-check').onclick=()=>{photoNavigation=true;photoCancelled=false;externalUrl=photoLink;externalNavigation=true;photoWait(true);return externalUi.photoReturn.onclick();};
    showExternal();if(externalUrl&&!dialog.open)dialog.showModal();
    shadow.querySelector('#menu').onclick=()=>{if(!dialog.open)dialog.showModal();void refreshMenu();};shadow.querySelector('#close').onclick=()=>dialog.close();
    let keyBusy=false,keyAction='replace';const keyForm=shadow.querySelector('#key-form'),keyStatus=shadow.querySelector('#key-status');
    async function refreshMenu(){try{const [me,keys]=await Promise.all([api('/api/me'),api('/api/webauthn/manage',{action:'info'})]);const finished=esiaPending&&!me.esiaPending;esiaPending=me.esiaPending===true;if(finished&&!photoNavigation){externalUrl=null;externalNavigation=false;}showExternal();shadow.querySelector('#key-info').textContent=keys.registered?'Ключ привязан к этому устройству.':'Ключ ещё не создан.';shadow.querySelector('#key-check').hidden=!keys.registered;shadow.querySelector('#key-remove').hidden=!keys.registered;shadow.querySelector('#key-replace').textContent=keys.registered?'Создать заново':'Создать ключ';}catch{keyStatus.textContent='Не удалось обновить сведения. Повторите открытие меню.';}}
    async function keyWork(work){if(keyBusy)return;keyBusy=true;keyForm.querySelectorAll?.('button').forEach(x=>x.disabled=true);try{await work();}catch(e){keyStatus.textContent=({access_denied:'Пароль Lab ID не подошёл.',rate_limited:'Слишком много попыток. Повторите позже.',access_setup_required:'Пароль Lab ID ещё не настроен на сервере.'})[e.message]||'Действие не завершено. Если ключ удалён в iOS, выберите «Создать заново».';}finally{keyBusy=false;keyForm.querySelectorAll?.('button').forEach(x=>x.disabled=false);}}
    shadow.querySelector('#key-check').onclick=()=>keyWork(async()=>{await window.LabWebAuthn.perform('access');keyStatus.textContent='Ключ успешно проверен.';});
    function keyConfirm(action){keyAction=action;keyForm.hidden=false;shadow.querySelector('#owner-password').value='';shadow.querySelector('#key-effect').textContent=action==='remove'?'Удалится привязка ключа и защищённый токен на этом устройстве. Профиль ID и вход MAX сохранятся.':'Старая привязка останется, пока новый ключ не будет успешно создан. Вход MAX и профиль ID сохранятся.';}
    shadow.querySelector('#key-replace').onclick=()=>keyConfirm('replace');shadow.querySelector('#key-remove').onclick=()=>keyConfirm('remove');
    shadow.querySelector('#key-cancel').onclick=()=>{keyForm.hidden=true;shadow.querySelector('#owner-password').value='';};
    keyForm.onsubmit=e=>{e.preventDefault();void keyWork(async()=>{const input=shadow.querySelector('#owner-password'),password=input.value;input.value='';await api('/api/webauthn/manage',{action:keyAction,password});if(keyAction==='replace')await window.LabWebAuthn.perform('replace');keyForm.hidden=true;keyStatus.textContent=keyAction==='replace'?'Новый ключ создан.':'Привязка удалена. Ключ в приложении «Пароли» iOS удаляется отдельно.';await refreshMenu();});};
    shadow.querySelector('#access-lock').onclick=()=>keyWork(async()=>{await api('/api/access/logout',{});location.replace('/access');});
    shadow.querySelector('#external-cancel').onclick=async()=>{try{if(nativeMode&&photoNavigation)await api('/api/native/photo/cancel',{});if(!photoNavigation&&esiaPending){await api('/api/external/cancel',{});esiaPending=false;}photoWait(false);photoMessage='';photoCancelled=photoNavigation;photoNavigation=false;externalUrl=null;externalNavigation=false;showExternal();navigationEvent('external_cancel');dialog.close();}catch{status.textContent='Не удалось отменить ожидание. Повторите.';}};
    if(window.addEventListener)window.addEventListener('pageshow',()=>{if(dialog.open)void refreshMenu();});
    let callbackBusy=false;
    shadow.querySelector('form').onsubmit=async e=>{e.preventDefault();if(callbackBusy)return;const input=shadow.querySelector('input'),submit=shadow.querySelector('form button'),url=input.value;input.value='';callbackBusy=true;submit.disabled=true;status.dataset.tone='neutral';status.textContent='Проверяем возврат…';try{const r=await api('/api/callback',{url});externalUrl=null;externalUi.link.removeAttribute('href');externalUi.section.hidden=true;externalNavigation=false;status.textContent=r.error||'Возврат обработан';location.assign('/id');}catch(e){status.dataset.tone='error';status.textContent='Возврат не завершён: '+e.message;}finally{callbackBusy=false;submit.disabled=false;}};
    shadow.querySelector('#logout').onclick=async()=>{const button=shadow.querySelector('#logout');button.disabled=true;try{await api('/api/logout',{});location.assign('/');}catch{status.dataset.tone='error';status.textContent='Не удалось выйти. Повторите попытку.';button.disabled=false;}};
  });
})();
