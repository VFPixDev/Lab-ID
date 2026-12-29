import WebSocket from 'ws';
import {frame,parseFrame} from './max-protocol.ts';
import {auditContext} from './audit.mjs';
export const BOT_ID=8250447;
export class MaxConnection {
  constructor(record,audit,{endpoint='wss://api.oneme.ru/websocket'}={}){this.record=record;this.audit=audit;this.endpoint=endpoint;this.seq=0;this.pending=new Map();this.socket=null;this.connecting=null;this.ready=false;}
  async connect(){
    if(this.connecting)return this.connecting;
    if(this.ready&&this.socket?.readyState===WebSocket.OPEN)return;
    if(this.socket)this.disconnect(this.socket);
    const operation=this.open();this.connecting=operation;
    try{await operation;}finally{if(this.connecting===operation)this.connecting=null;}
  }
  async open(){
    const started=Date.now();
    const ws=new WebSocket(this.endpoint,{origin:'https://web.max.ru',handshakeTimeout:20000,maxPayload:8*1024*1024});this.socket=ws;this.ready=false;
    ws.on('message',data=>{if(this.socket!==ws)return;try{
      const p=parseFrame(new Uint8Array(data)),task=this.pending.get(p.seq);
      const log=()=>this.audit.log('max.response',{opcode:p.opcode,seq:p.seq,cmd:p.cmd,elapsedMs:task?Date.now()-task.started:undefined,payload:p.payload});
      if(task?.context)auditContext.run(task.context,log);else log();
      if(p.cmd===0){if(p.opcode===1)ws.send(frame(1,p.seq,1));return;}
      if(!task||task.ws!==ws||task.opcode!==p.opcode)return;clearTimeout(task.timer);this.pending.delete(p.seq);
      if(p.cmd===1)task.resolve(p.payload);else{const e=Error('max_request_failed'),code=typeof p.payload?.error==='string'?p.payload.error:p.payload?.error?.code;e.code=typeof code==='string'&&/^[\w.:-]{1,100}$/.test(code)?code:'MAX_ERROR';task.reject(e);}
    }catch{this.audit.log('max.transport',{error:'invalid_frame'});this.disconnect(ws);}});
    ws.on('error',()=>this.audit.log('max.transport',{error:'socket_error'}));
    ws.on('close',()=>this.disconnect(ws));
    try{
      await new Promise((resolve,reject)=>{const opened=()=>{cleanup();resolve();},failed=()=>{cleanup();reject(Error('max_connection_failed'));},cleanup=()=>{ws.off('open',opened);ws.off('error',failed);ws.off('close',failed);};ws.once('open',opened);ws.once('error',failed);ws.once('close',failed);});
      await this.request(6,{deviceId:this.record.deviceId,userAgent:{deviceType:'WEB',pushDeviceType:'WEBPUSH',locale:'ru',deviceLocale:'ru',osVersion:this.record.osVersion||'iOS',deviceName:'Lab ID',headerUserAgent:this.record.userAgent||'Lab ID',isPwa:true,appVersion:process.env.MAX_APP_VERSION||'26.8.8',screen:'844x390 3.0x',timezone:'Europe/Moscow'}});
      if(this.record.token)await this.login(this.record.token);
      if(this.socket!==ws)throw Error('max_disconnected');this.ready=true;
      this.audit.log('max.connected',{elapsedMs:Date.now()-started,deviceName:'Lab ID'});
      this.ping=setInterval(()=>{if(this.socket===ws)this.request(1,{interactive:false}).catch(()=>this.disconnect(ws));},30000);this.ping.unref();
    }catch(e){this.disconnect(ws);throw e;}
  }
  request(opcode,payload=null){
    let seq;do{seq=this.seq=this.seq>=32760?1:this.seq+1;}while(this.pending.has(seq));
    return new Promise((resolve,reject)=>{
      const ws=this.socket;if(ws?.readyState!==WebSocket.OPEN)return reject(Error('max_not_connected'));
      const context=auditContext.getStore(),started=Date.now(),timer=setTimeout(()=>{this.pending.delete(seq);this.audit.log('max.timeout',{opcode,seq,elapsedMs:Date.now()-started});reject(Error('max_timeout'));},25000);
      this.pending.set(seq,{resolve,reject,timer,ws,opcode,started,context});this.audit.log('max.request',{opcode,seq,payload});
      try{ws.send(frame(0,seq,opcode,payload),err=>{if(err){const task=this.pending.get(seq);if(task?.ws===ws){clearTimeout(task.timer);this.pending.delete(seq);task.reject(Error('max_send_failed'));}}});}catch{clearTimeout(timer);this.pending.delete(seq);reject(Error('max_send_failed'));}
    });
  }
  login(token){return this.request(19,{token,chatsCount:0,interactive:false,chatsSync:0,contactsSync:0,presenceSync:-1,draftsSync:0});}
  async launch(startParam){
    await this.connect();
    const payload=await this.request(160,{botId:BOT_ID,...startParam?{startParam}:{}});
    const url=new URL(payload?.url);
    if(url.protocol!=='https:'||url.hostname!=='digital-id.max.ru'||url.username||url.password||url.port)throw Error('unexpected_id_destination');
    const auth=new URLSearchParams(url.hash.slice(1)).getAll('WebAppData');
    if(auth.length!==1||!auth[0].trim())throw Error('missing_id_authorization');
    return url;
  }
  disconnect(ws){
    if(this.socket===ws){clearInterval(this.ping);this.socket=null;this.ready=false;}
    for(const [seq,task]of this.pending){if(task.ws===ws){clearTimeout(task.timer);task.reject(Error('max_disconnected'));this.pending.delete(seq);}}
    if(ws&&ws.readyState!==WebSocket.CLOSED)ws.terminate();
  }
  close(){this.disconnect(this.socket);}
}
