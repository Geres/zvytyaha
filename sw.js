const C='zvytyaha-cache-2';
self.addEventListener('install',e=>{e.waitUntil(caches.open(C).then(c=>c.addAll(['./','./index.html','./manifest.json','./icon-192.png','./icon-512.png','./icon-maskable-512.png'])).then(()=>self.skipWaiting()))});
self.addEventListener('activate',e=>{e.waitUntil(self.clients.claim())});
// Спершу мережа: щойно на сервері нова версія — планшет її отримує; без інтернету — остання збережена.
self.addEventListener('fetch',e=>{if(e.request.method!=='GET')return;
 // Godot-версія в /play/ велика: її кешує сам браузер, а не цей сервіс-воркер
 if(new URL(e.request.url).pathname.includes('/play/'))return;
 e.respondWith(fetch(e.request,{cache:'no-store'}).then(res=>{if(res.ok&&new URL(e.request.url).origin===location.origin){const cp=res.clone();caches.open(C).then(c=>c.put(e.request,cp))}return res}).catch(()=>caches.match(e.request).then(r=>r||caches.match('./index.html'))))});
