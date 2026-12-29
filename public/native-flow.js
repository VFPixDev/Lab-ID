(()=>{
  const status=document.querySelector('#status'),title=document.querySelector('#title'),open=document.querySelector('#open');
  let fragment=location.hash.slice(1);history.replaceState(null,'',location.pathname);
  async function send(path,body){const r=await fetch(path,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify(body)});const result=await r.json();if(!r.ok)throw Error(result.error||'request_failed');return result;}
  const messages={native_pair_expired:'Ссылка переноса истекла. Создайте новую в меню Safari PWA.',native_photo_not_started:'В этой сессии нет активного создания фото. Начните его из Lab ID.',access_required:'Сначала подтвердите доступ к Lab ID. Запрос возврата пока не отправлен.',login_required:'Нужен сохранённый вход MAX. Перенесите вход из PWA через её меню.',invalid_callback:'Формат возврата отличается от поддерживаемого. Ссылка не отправлена в MAX.',callback_expired:'MAX выдал короткоживущую ссылку, срок которой уже истёк.',callback_state_mismatch:'Возврат не соответствует текущему подключению Госуслуг.'};
  void(async()=>{try{
    const pairing=location.pathname==='/native-pair';let result;
    if(pairing){title.textContent='Перенос входа';if(!/^[a-f0-9]{64}$/.test(fragment))throw Error('native_pair_expired');result=await send('/api/native/pair/finish',{ticket:fragment});}
    else{if(!fragment.startsWith('callback='))throw Error('invalid_callback');const value=fragment.slice(9);if(value.length>30000||!/^[A-Za-z0-9_-]+$/.test(value))throw Error('invalid_callback');const bytes=Uint8Array.from(atob(value.replace(/-/g,'+').replace(/_/g,'/')),c=>c.charCodeAt(0));const url=new TextDecoder().decode(bytes);result=await send('/api/native/callback',{url});}
    fragment='';if(result.error){status.textContent='MAX отклонил возврат: '+result.error;open.hidden=false;return;}
    status.textContent=pairing?'Вход и устройство перенесены. Открываем Lab ID…':'Возврат обработан. Открываем официальный ID…';location.replace(pairing?'/native':'/id');
  }catch(e){fragment='';status.textContent=messages[e.message]||'Запрос не завершён. Профиль и сохранённый вход оставлены. Повторите действие из приложения.';open.hidden=false;}})();
})();
