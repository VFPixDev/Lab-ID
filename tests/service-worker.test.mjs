import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {runInNewContext} from 'node:vm';

test('shell caching leaves other caches, signed query strings, redirects and ID responses alone',async()=>{
  const origin='https://example.test',events={},removed=[],stored=[];
  const self={location:{origin},clients:{async claim(){}},addEventListener(key,handler){events[key]=handler;}};
  const caches={
    async keys(){return ['lab-id-shell-v9','another-app'];},
    async delete(key){removed.push(key);},
    async open(){return {async put(req){stored.push(req.url);}};}
  };
  let redirected=false;
  await runInNewContext(await readFile(new URL('../public/sw.js',import.meta.url),'utf8'),{
    self,caches,URL,fetch:async()=>({ok:true,redirected,clone(){return {};}})
  });
  const pending=[];
  const event={waitUntil(p){pending.push(p);},respondWith(p){pending.push(p);}};
  events.activate(event);
  await Promise.all(pending);
  assert.deepEqual(removed,['lab-id-shell-v9']);
  pending.length=0;
  for(const path of ['/app.js?code=synthetic','/id','/api/me','/upstream/example','/callback']){
    events.fetch({...event,request:{method:'GET',url:origin+path}});
  }
  assert.equal(pending.length,0);
  const request={method:'GET',url:origin+'/app.js'};
  events.fetch({...event,request});
  await Promise.all(pending);
  redirected=true;
  events.fetch({...event,request});
  await Promise.all(pending);
  assert.deepEqual(stored,[request.url]);
});
