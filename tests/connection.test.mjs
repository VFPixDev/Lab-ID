import {test} from 'node:test';
import assert from 'node:assert/strict';
import {WebSocketServer} from 'ws';
import {MaxConnection} from '../src/max-connection.mjs';
import {frame,parseFrame} from '../src/max-protocol.ts';
const audit={log(){}};
test('parallel restores wait for session init and login; closed generation cannot affect the next socket',async()=>{
  const server=new WebSocketServer({host:'127.0.0.1',port:0});await new Promise(r=>server.once('listening',r));
  const opcodes=[];server.on('connection',ws=>ws.on('message',raw=>{const p=parseFrame(new Uint8Array(raw));opcodes.push(p.opcode);const response=p.opcode===160?{url:'https://digital-id.max.ru/#WebAppData=synthetic'}:{};setTimeout(()=>{if(ws.readyState===1)ws.send(frame(1,p.seq,p.opcode,response));},p.opcode===6?30:1);}));
  const record={deviceId:'synthetic-device',token:'synthetic-token'},c=new MaxConnection(record,audit,{endpoint:`ws://127.0.0.1:${server.address().port}`});
  try{
    await Promise.all([c.connect(),c.launch(),c.launch()]);assert.deepEqual(opcodes.slice(0,2),[6,19]);assert.equal(opcodes.filter(o=>o===6).length,1);assert.equal(opcodes.filter(o=>o===160).length,2);
    c.close();await c.launch();assert.equal(c.ready,true);assert.deepEqual(opcodes.slice(4),[6,19,160]);assert.equal(record.token,'synthetic-token');
  }finally{c.close();await new Promise(r=>server.close(r));}
});

test('launch validates one nonempty WebAppData fragment without rewriting it',async()=>{
  const connection=new MaxConnection({},audit);
  connection.connect=async()=>{};
  const base='https://digital-id.max.ru/#';
  for(const hash of ['','WebAppData=','WebAppData=%20','WebAppData=one&WebAppData=two']){
    connection.request=async()=>({url:base+hash});
    await assert.rejects(connection.launch(),/missing_id_authorization/);
  }
  const valid=base+'WebAppData=start_param%3DERROR_PHONE_MISMATCH%26hash%3Dsynthetic';
  connection.request=async()=>({url:valid});
  assert.equal((await connection.launch()).href,valid);
});
