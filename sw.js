// Service worker de NextStop360: permite instalar la app y usarla sin conexión.
// Cambia CACHE en cada versión para que los móviles descarguen los archivos nuevos.
const CACHE = 'nextstop360-v0.6.0';
const FILES = [
  './', 'index.html', 'data.json', 'manifest.webmanifest',
  'icon.svg', 'icon-180.png', 'icon-192.png', 'icon-512.png', 'icon-maskable-512.png',
  'leaflet/leaflet.js', 'leaflet/leaflet.css'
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
