/* Brisa · service worker
   - Siempre pide primero la versión nueva a internet (así nunca queda una copia vieja).
   - Si no hay conexión, usa la última copia guardada para que la app abra igual.
   - No toca las consultas a Supabase (datos en tiempo real). */
const CACHE = 'brisa-v9';
const SHELL = ['./', './index.html', './supabase.js?v=2.75.1', './manifest.webmanifest',
  './icon-192.png', './icon-512.png', './icon-maskable-512.png', './apple-touch-icon.png', './favicon.png',
  './emergenciainicio.mp3?v=2', './emergencialarga.mp3?v=2', './sounds/momento-pileta.mp3', './sounds/momento-lluvia.mp3', './sounds/momento-foto.mp3', './sounds/momento-cierre.mp3'];

self.addEventListener('install', e => {
  e.waitUntil(caches.open(CACHE).then(c => Promise.allSettled(SHELL.map(u => c.add(u)))).then(() => self.skipWaiting()));
});

self.addEventListener('activate', e => {
  e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k !== CACHE).map(k => caches.delete(k)))).then(() => self.clients.claim()));
});

self.addEventListener('fetch', e => {
  const req = e.request, url = new URL(req.url);
  if (req.method !== 'GET' || url.origin !== self.location.origin) return;
  const keep = !/[?&](r|d)=/.test(url.search); // pruebas de supabase.js con número aleatorio: no se guardan
  if (url.pathname.includes('/descargas/')) return; // la app de Android se descarga directo, sin guardarla
  e.respondWith(
    fetch(req, req.mode === 'navigate' || /\/(index\.html)?$/.test(url.pathname) ? { cache: 'no-store' } : undefined).then(res => {
      if (res.ok && res.status === 200 && keep) { const cp = res.clone(); caches.open(CACHE).then(c => c.put(req, cp)); }
      return res;
    }).catch(() => caches.match(req).then(m => m || (req.mode === 'navigate' ? caches.match('./index.html') : Response.error())))
  );
});

/* Tocar una notificación abre (o trae al frente) la app */
self.addEventListener('notificationclick', e => {
  e.notification.close();
  e.waitUntil(self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then(cs => {
    const c = cs.find(x => x.url.startsWith(self.registration.scope));
    return c ? c.focus() : self.clients.openWindow('./');
  }));
});

/* Notificaciones push desde el servidor (llegan aunque la app esté cerrada) */
self.addEventListener('push', e => {
  let d = {};
  try { d = e.data ? e.data.json() : {}; } catch (x) { d = { title: e.data && e.data.text() }; }
  e.waitUntil(self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then(cs => {
    // Si Brisa está abierta y a la vista, ya suena y muestra el aviso adentro: no se duplica.
    // EXCEPTO en iPhone/iPad: si un aviso llega y no se muestra, el iPhone da de baja los avisos de la app.
    const ios = /iPhone|iPad|iPod|Macintosh/.test(self.navigator.userAgent) && !/Android/.test(self.navigator.userAgent);
    if (!ios && cs.some(c => c.visibilityState === 'visible')) return;
    return self.registration.showNotification(d.title || 'Brisa', {
      body: d.body || '', tag: d.tag || 'brisa', icon: 'icon-192.png', badge: 'icon-192.png',
      renotify: true, requireInteraction: !!d.urgent, vibrate: d.urgent ? [500, 150, 500, 150, 900, 150, 500, 150, 900] : [200, 100, 200]
    });
  }));
});

/* El navegador renovó (o perdió) la suscripción a los avisos: se vuelve a suscribir sola
   y se le avisa a la app abierta para que la registre en el servidor. Si la app está cerrada,
   se registra la próxima vez que se abra (Brisa revisa los avisos cada vez que se abre). */
self.addEventListener('pushsubscriptionchange', e => {
  e.waitUntil((async () => {
    try {
      const old = e.oldSubscription;
      const key = old && old.options && old.options.applicationServerKey;
      if (key && !e.newSubscription) await self.registration.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: key });
    } catch (x) { /* se reintenta al abrir la app */ }
    const cs = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
    cs.forEach(c => c.postMessage({ type: 'push-resync' }));
  })());
});
