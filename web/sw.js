// Service worker: uygulama kabuğu ve büyük kütüphaneler önbellekte; sahada zayıf internette de açılır.
const SURUM = 'alan-olcum-v4';
const KABUK = [
  './', 'index.html', 'manifest.webmanifest', 'css/app.css',
  'js/app.js', 'js/db.js', 'js/kareSecici.js', 'js/kurallar.js', 'js/plakaIsci.js',
  'ikon/ikon-180.png', 'ikon/ikon-192.png', 'ikon/ikon-512.png',
  'ar/cetvel.usdz', 'ar/cetvel.png', 'ar/ornek_bahce.usdz', 'ar/ornek_bahce.png',
];

self.addEventListener('install', (e) => {
  e.waitUntil(caches.open(SURUM).then((c) => c.addAll(KABUK)).then(() => self.skipWaiting()));
});

self.addEventListener('activate', (e) => {
  e.waitUntil(
    caches.keys().then((ad) => Promise.all(ad.filter((a) => a !== SURUM).map((a) => caches.delete(a)))).then(() => self.clients.claim()),
  );
});

self.addEventListener('fetch', (e) => {
  if (e.request.method !== 'GET') return;
  const url = new URL(e.request.url);
  const cdn = url.hostname === 'cdn.jsdelivr.net';
  // Kendi dosyalarımız: önce ağ (güncel kalsın), olmazsa önbellek. CDN kütüphaneleri: önce önbellek.
  e.respondWith(
    (cdn ? caches.match(e.request) : Promise.resolve(null)).then(
      (onbellek) =>
        onbellek ||
        fetch(e.request)
          .then((yanit) => {
            if (yanit.ok && (cdn || url.origin === location.origin)) {
              const kopya = yanit.clone();
              caches.open(SURUM).then((c) => c.put(e.request, kopya));
            }
            return yanit;
          })
          .catch(() => caches.match(e.request)),
    ),
  );
});
