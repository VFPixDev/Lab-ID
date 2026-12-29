// Cache only exact local shell URLs. Query strings may contain one-use data.
const PREFIX='lab-id-shell-',CACHE=PREFIX+'v10';
const SHELL=['/access.js','/style.css','/panel.css','/icon.svg','/favicon.png','/favicon.svg','/icon-maskable.png','/app.js','/phone-format.js','/icon-192.png','/icon-512.png','/apple-touch-icon.png'];
self.addEventListener('install',event=>event.waitUntil(caches.open(CACHE).then(cache=>cache.addAll(SHELL))));
self.addEventListener('activate',event=>event.waitUntil(
  caches.keys().then(keys=>Promise.all(keys.filter(k=>k.startsWith(PREFIX)&&k!==CACHE).map(k=>caches.delete(k))))
    .then(()=>self.clients.claim())
));
self.addEventListener('fetch',event=>{
  const {request}=event,u=new URL(request.url);
  if(request.method!=='GET'||u.origin!==self.location.origin||u.search||u.hash||!SHELL.includes(u.pathname))return;
  const network=fetch(request);
  // Clone the response before respondWith consumes its stream. Cache updates
  // are best-effort and must never turn a valid network response into an error.
  event.waitUntil(network.then(response=>{
    if(!response.ok||response.redirected)return;
    const copy=response.clone();
    return caches.open(CACHE).then(cache=>cache.put(request,copy));
  }).catch(()=>{}));
  event.respondWith(network.catch(()=>caches.open(CACHE).then(cache=>cache.match(request))));
});
