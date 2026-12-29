import {emitKeypressEvents} from 'node:readline';
import {resolve} from 'node:path';
import {configureAccess} from '../src/access.mjs';

if(!process.stdin.isTTY){console.error('Запустите с интерактивным терминалом (-it).');process.exit(1);}
emitKeypressEvents(process.stdin);
async function prompt(label){
  process.stdout.write(label);process.stdin.setRawMode(true);process.stdin.resume();let value='';
  return new Promise((resolve,reject)=>{
    const done=(error)=>{process.stdin.off('keypress',onKey);process.stdin.setRawMode(false);process.stdin.pause();process.stdout.write('\n');error?reject(error):resolve(value);};
    function onKey(text,key){
      if(key?.ctrl&&key.name==='c')return done(Error('cancelled'));
      if(key?.name==='return')return done();
      if(key?.name==='backspace'){value=[...value].slice(0,-1).join('');return;}
      if(text&&!key?.ctrl&&!key?.meta&&!/[\x00-\x1f\x7f]/.test(text)&&value.length+text.length<=256)value+=text;
    }
    process.stdin.on('keypress',onKey);
  });
}
try{
  console.log('Пароль доступа к Lab ID. Минимум 12 символов. Ввод скрыт.');
  const password=await prompt('Новый пароль: '),confirmation=await prompt('Повторите: ');
  if(password!==confirmation)throw Error('mismatch');
  await configureAccess(process.env.DATA_DIR||resolve('data'),password);
  console.log('Готово. Старые допуски устройств отозваны; сохранённые сессии MAX оставлены.');
}catch(e){console.error(({cancelled:'Отменено.',mismatch:'Пароли не совпадают.',access_password_length:'Нужен пароль от 12 до 256 символов.'})[e.message]||'Не удалось сохранить настройку доступа.');process.exitCode=1;}
