/* Eyeball's service worker. It serves the newest page whenever the network answers, and the last good copy when it
   does not, so the Daily can be played offline. Only files from the site itself are touched; nothing else is cached. */
const CACHE = 'eyeball-v2';
const SHELL = ['./', 'manifest.webmanifest', 'fonts/fraunces.woff2', 'fonts/fraunces-italic.woff2', 'fonts/hanken.woff2', 'icons/icon-192.png', 'icons/apple-touch-icon.png'];
self.addEventListener('install', e => { e.waitUntil(caches.open(CACHE).then(c => c.addAll(SHELL.map(u => new Request(u, { cache: 'reload' })))).then(() => self.skipWaiting())); });
self.addEventListener('activate', e => { e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k !== CACHE).map(k => caches.delete(k)))).then(() => self.clients.claim())); });
self.addEventListener('fetch', e => {
  const r = e.request; if (r.method !== 'GET') return;
  const u = new URL(r.url); if (u.origin !== location.origin) return;
  const nav = r.mode === 'navigate', key = nav ? './' : r;
  /* pages are always checked with the server, so a new version shows up at once instead of after the usual ten minutes */
  e.respondWith(fetch(nav ? r.url : r, nav ? { cache: 'no-cache', credentials: 'same-origin' } : undefined).then(res => {
    if (res.ok && res.type === 'basic') { const copy = res.clone(); e.waitUntil(caches.open(CACHE).then(c => c.put(key, copy))); }
    return res;
  }).catch(() => caches.match(key).then(m => m || Response.error())));
});
