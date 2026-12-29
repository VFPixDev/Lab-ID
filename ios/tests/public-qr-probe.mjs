// Public, unauthenticated handshake + QR issuance only. No SMS, login, or identity commands.
// Never print/store the returned trackId or QR URL.
import {randomUUID} from 'node:crypto';
import {MaxConnection} from '../../src/max-connection.mjs';
const c=new MaxConnection({deviceId:randomUUID(),userAgent:'Lab ID',osVersion:'iOS'}, {log(){}});
try {
 await c.connect();
 const r=await c.request(288);
 const u=new URL(r.qrLink);
 console.log(JSON.stringify({handshake:'accepted',opcode:288,scheme:u.protocol,host:u.hostname,path:u.pathname==='/:auth'?'/:auth':u.pathname.startsWith('/:auth/')?'/:auth/<redacted>':'other',queryKeys:[...u.searchParams.keys()].map(k=>['token','trackId','hash'].includes(k)?k:'other'),trackIdType:typeof r.trackId,ttlType:typeof r.ttl,ttl:r.ttl,pollingInterval:r.pollingInterval??r.pollInterval}));
} finally {c.close();}
