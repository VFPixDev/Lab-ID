// Rasterize the project-owned SVG. Supply a local sharp package path if sharp
// is provided by a design runtime instead of the project's production deps.
import {createRequire} from 'node:module';
import {fileURLToPath} from 'node:url';
import {readFile,writeFile} from 'node:fs/promises';
const require=createRequire(import.meta.url),sharp=require(process.argv[2]||'sharp');
const root=new URL('../public/',import.meta.url),svg=await readFile(new URL('icon.svg',root),'utf8');
const favicon=svg.replace('viewBox="0 0 512 512"','viewBox="96 96 320 320"');
await writeFile(new URL('favicon.svg',root),favicon);
for(const [name,size,opaque] of [['icon-192.png',192,false],['icon-512.png',512,false],['icon-maskable.png',512,true],['apple-touch-icon.png',180,true],['favicon.png',32,false]]){
  const source=name==='favicon.png'?favicon:opaque?svg.replace('rx="112"','rx="0"'):svg;
  await sharp(Buffer.from(source)).resize(size,size).png().toFile(fileURLToPath(new URL(name,root)));
}
const png=await readFile(new URL('favicon.png',root));
const header=Buffer.alloc(22);header.writeUInt16LE(1,2);header.writeUInt16LE(1,4);header[6]=header[7]=32;header.writeUInt16LE(1,10);header.writeUInt16LE(32,12);header.writeUInt32LE(png.length,14);header.writeUInt32LE(22,18);
await writeFile(new URL('favicon.ico',root),Buffer.concat([header,png]));
console.log('Lab ID icons: favicon, Apple, 192/512 and maskable generated.');
