// Validates the official return destination; only MAX verifies the authorization code.
export function callbackUrl(raw:string):string {
 if(raw.length>20000)throw Error('Ссылка слишком длинная');
 let u:URL;try{u=new URL(raw.trim());}catch{throw Error('Вставь полную ссылку из адресной строки MAX после Госуслуг');}
 if(u.protocol!=='https:'||u.hostname!=='max.ru'||u.username||u.password||u.port||!['/:current','/'].includes(u.pathname)||u.searchParams.get('externalCallback')!=='1'||u.searchParams.get('type')!=='4')throw Error('Нужна ссылка возврата из Госуслуг: https://max.ru/:current?externalCallback=1&type=4…');
 if(u.hash||['externalCallback','type','code','state'].some(key=>u.searchParams.getAll(key).length!==1))throw Error('invalid_callback');
 const code=u.searchParams.get('code'),state=u.searchParams.get('state');
 if(!code||code.length>16000||!state||state.length>2048)throw Error('В ссылке нет кода или состояния подключения');
 return u.href;
}
export function callbackLaunch(payload:unknown):{botId:number;startParam?:string}|null {
 function search(value:any,depth:number):{botId:number;startParam?:string}|null {
  if(depth>4||!value||typeof value!=='object')return null;
  const id=Number(value.botId??value.bot_id);
  if(id===8250447){const param=value.startParam??value.start_param;return {botId:id,...typeof param==='string'&&param?{startParam:param}:{}};}
  for(const key of ['data','result','response']){const found=search(value[key],depth+1);if(found)return found;}return null;
 }
 return search(payload,0);
}
export function callbackExpired(raw:string,now=Date.now()):boolean {
 // Expiry is an advisory check, not signature validation.
 try{const u=new URL(raw),code=u.searchParams.get('code')||'';const part=code.split('.')[1];if(!part)return false;const p=JSON.parse(atob(part.replace(/-/g,'+').replace(/_/g,'/')));return typeof p.exp==='number'&&p.exp*1000<=now;}catch{return false;}
}
// These are the business outcomes handled by the official ID page's start-param parser.
const guErrors=new Set(['ERROR_PHONE_MISMATCH','ERROR_PHONE_NO_GRANTS','ERROR_DIFFERENT_PHOTO_ALREADY_EXISTS','ERROR_ACCESS_DENIED','ERROR_ACCOUNT_NOT_TRUSTED','ERROR_STATE_NOT_FOUND','ERROR_ACCOUNT_ALREADY_TAKEN','ERROR_OID_MISMATCH','ERROR_UID_MISMATCH','ERROR_DIFFERENT_ACCOUNT_ALREADY_BOUND']);
export function gosuslugiError(param:unknown):string|undefined {
 if(typeof param!=='string'||!param||param.length>16000)return;
 if(guErrors.has(param))return param;
 if(param.startsWith('ERROR_'))return 'ERROR_UNKNOWN';
 try{const base=param.replace(/-/g,'+').replace(/_/g,'/');const parsed=JSON.parse(atob(base.padEnd(Math.ceil(base.length/4)*4,'=')));if(parsed&&typeof parsed==='object'&&!Array.isArray(parsed)&&guErrors.has(parsed.guError))return parsed.guError;}catch{}
}
export function launchGosuslugiError(initData:string,returnedParam?:string):string|undefined {
 return gosuslugiError(new URLSearchParams(initData).get('start_param'))||gosuslugiError(returnedParam);
}
export function gosuslugiErrorMessage(code:string):string {
 if(code==='ERROR_PHONE_MISMATCH')return 'Разные номера телефонов в MAX и на Госуслугах. Чтобы использовать цифровой ID, номера должны совпадать.';
 if(code==='ERROR_STATE_NOT_FOUND')return 'Сервис не нашёл попытку подключения Госуслуг. Подготовь новое подключение.';
 if(code==='ERROR_ACCESS_DENIED')return 'Доступ к данным Госуслуг не предоставлен. Подключение не завершено.';
 if(code==='ERROR_PHONE_NO_GRANTS')return 'Не предоставлено разрешение на получение номера телефона из Госуслуг.';
 if(code==='ERROR_ACCOUNT_NOT_TRUSTED')return 'MAX не принял уровень подтверждения учётной записи Госуслуг.';
 return 'MAX отклонил привязку Госуслуг. Код: '+(guErrors.has(code)?code:'ERROR_UNKNOWN')+'.';
}
