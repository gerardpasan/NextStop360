// Service worker de NextStop360: permite instalar la app y usarla sin conexión.
// Cambia CACHE en cada versión para que los móviles descarguen los archivos nuevos.
const CACHE = 'nextstop360-v1.4.0';
const FILES = [
  './', 'index.html', 'data.json', 'bici.json', 'manifest.webmanifest',
  'icon.svg', 'icon-180.png', 'icon-192.png', 'icon-512.png', 'icon-maskable-512.png',
  'leaflet.js', 'leaflet.css', 'uso360.js', 'aviso360.js', 'privacidad360.js', 'atras360.js', 'colores360.js', 'novedades.json'
];

self.addEventListener('install', e => {
  e.waitUntil(caches.open(CACHE).then(c => c.addAll(FILES)).then(() => self.skipWaiting()));
});

self.addEventListener('activate', e => {
  e.waitUntil(caches.keys()
    .then(keys => Promise.all(keys.filter(k => k !== CACHE).map(k => caches.delete(k))))
    .then(() => self.clients.claim()));
});

self.addEventListener('fetch', e => {
  const url = new URL(e.request.url);
  if (e.request.method !== 'GET') return;
  // Mapas de OpenStreetMap: se guardan los que ya has visto
  if (url.hostname === 'tile.openstreetmap.org') {
    e.respondWith(caches.open(CACHE + '-mapa').then(async c => {
      const hit = await c.match(e.request);
      if (hit) return hit;
      const res = await fetch(e.request);
      if (res.ok) c.put(e.request, res.clone());
      return res;
    }));
    return;
  }
  if (url.origin !== location.origin) return;
  // La app y los datos: primero la red (para tener lo último) y, sin conexión, la copia guardada
  e.respondWith(fetch(e.request).then(res => {
    if (res.ok) { const copy = res.clone(); caches.open(CACHE).then(c => c.put(e.request, copy)); }
    return res;
  }).catch(() => caches.match(e.request).then(r => r || caches.match('index.html'))));
});

// Avisos push: «Gerard ha llegado»
self.addEventListener('push', e => {
  let d = {};
  try { d = e.data ? e.data.json() : {}; } catch (err) { d = { title: 'NextStop360', body: e.data ? e.data.text() : '' }; }
  const alarma = d.tipo === 'alarma';
  e.waitUntil(self.registration.showNotification(d.title || 'NextStop360', {
    body: d.body || '', tag: d.tag || 'ns360', renotify: true,
    icon: 'icon-192.png', badge: 'icon-192.png',
    // Las alarmas de bajada vibran más y no se cierran solas
    vibrate: alarma ? [800, 300, 800, 300, 800, 300, 800, 300, 800] : [200, 100, 200],
    requireInteraction: alarma, silent: false,
    data: { url: d.url || './' }
  }));
});

// Al tocar la notificación se abre (o se enfoca) la app en ese viaje
self.addEventListener('notificationclick', e => {
  e.notification.close();
  const url = new URL(e.notification.data && e.notification.data.url || './', self.registration.scope).href;
  e.waitUntil(self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then(list => {
    for (const c of list) { if ('focus' in c) { c.navigate(url).catch(() => {}); return c.focus(); } }
    return self.clients.openWindow(url);
  }));
});
