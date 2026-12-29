document.querySelector('#retry-logout')?.addEventListener('click',async()=>{
  const button=document.querySelector('#retry-logout');button.disabled=true;
  try{const r=await fetch('/api/logout',{method:'POST',headers:{'Content-Type':'application/json'},body:'{}'});if(!r.ok)throw Error();location.assign('/');}
  catch{button.disabled=false;button.textContent='Не удалось выйти. Повторить';}
});
