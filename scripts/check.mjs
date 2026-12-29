import {readdir} from 'node:fs/promises';
import {spawnSync} from 'node:child_process';
for(const directory of ['src','public','scripts'])for(const file of await readdir(directory)){
  if(!/\.(?:mjs|js|ts)$/.test(file))continue;
  const r=spawnSync(process.execPath,['--check',`${directory}/${file}`],{stdio:'inherit'});if(r.status!==0)process.exit(r.status||1);
}
