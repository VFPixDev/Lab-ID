export function phoneDigits(value){
  let digits=String(value).replace(/\D/g,'');
  if(digits.startsWith('8'))digits='7'+digits.slice(1);
  else if(digits&&!digits.startsWith('7'))digits='7'+digits;
  return (digits||'7').slice(0,11);
}
export function formatPhone(value){
  const digits=phoneDigits(value),national=digits.slice(1);
  let result='+7';
  if(!national)return result+' ';
  result+=' ('+national.slice(0,3);
  if(national.length>=3)result+=') ';
  if(national.length>3)result+=national.slice(3,6);
  if(national.length>6)result+='-'+national.slice(6,8);
  if(national.length>8)result+='-'+national.slice(8,10);
  return result;
}
export function completePhone(value){const digits=phoneDigits(value);if(digits.length!==11)throw Error('invalid_phone');return '+'+digits;}
