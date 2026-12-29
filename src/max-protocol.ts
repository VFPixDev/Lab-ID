import { encode, decode, ExtensionCodec } from '@msgpack/msgpack';
const extensions = new ExtensionCodec();
extensions.register({type:1,encode:()=>null,decode:(data)=>decode(data,{extensionCodec:extensions})});
export function frame(cmd:number,seq:number,opcode:number,payload:unknown=null):Uint8Array {
 const body=payload===null?new Uint8Array():encode(payload); const out=new Uint8Array(10+body.length),v=new DataView(out.buffer);
 v.setUint8(0,10);v.setUint8(1,cmd);v.setInt16(2,seq);v.setInt16(4,opcode);v.setUint32(6,body.length);out.set(body,10);return out;
}
function decompress(src:Uint8Array):Uint8Array {
 const out=new Uint8Array(8*1024*1024);let p=0,w=0;
 const extra=()=>{let n=0,b;do{if(p>=src.length)throw Error('Обрыв LZ4');b=src[p++];n+=b;}while(b===255);return n;};
 while(p<src.length){const t=src[p++];let n=t>>4;if(n===15)n+=extra();if(p+n>src.length||w+n>out.length)throw Error('Некорректный LZ4');out.set(src.subarray(p,p+n),w);p+=n;w+=n;if(p===src.length)break;
 if(p+2>src.length)throw Error('Обрыв LZ4');const offset=src[p++]|(src[p++]<<8);if(!offset||offset>w)throw Error('Смещение LZ4');let len=t&15;if(len===15)len+=extra();len+=4;if(w+len>out.length)throw Error('Ответ слишком большой');for(let j=0;j<len;j++){out[w]=out[w-offset];w++;}}
 return out.slice(0,w);
}
export function parseFrame(a:Uint8Array){if(a.length<10||a[0]!==10)throw Error('Неизвестный формат кадра');const v=new DataView(a.buffer,a.byteOffset,a.byteLength);const len=(a[7]<<16)|(a[8]<<8)|a[9];if(len+10!==a.length)throw Error('Неполный кадр');let body=a.subarray(10);if(a[6])body=decompress(body);return {cmd:a[1],seq:v.getInt16(2),opcode:v.getInt16(4),payload:len?decode(body,{extensionCodec:extensions}):null};}
