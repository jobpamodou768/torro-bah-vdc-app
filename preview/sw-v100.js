const CACHE_PREFIX = "torro-bah-vdc-preview-";
const CACHE = CACHE_PREFIX + "v135";
const FILES = [
  "./", "./index.html", "./styles-v60.css", "./research-module.css?v=3",
  "./app-v80.js", "./research-module.js?v=22", "./research-device-management.js?v=1", "./research-device-enrolment.js?v=2", "./research-device-key-vault.mjs", "./config-v51.js",
  "./qrcode-generator.js", "./qr-canvas-adapter.js",
  "./manifest.webmanifest", "./assets/torro-bah-vdc-icon.svg"
];
self.addEventListener("install", event => event.waitUntil(
  caches.open(CACHE).then(cache => cache.addAll(FILES)).then(() => self.skipWaiting())
));
self.addEventListener("activate", event => event.waitUntil(
  caches.keys().then(keys => Promise.all(keys
    .filter(key => key.startsWith(CACHE_PREFIX) && key !== CACHE)
    .map(key => caches.delete(key)))).then(() => self.clients.claim())
));
self.addEventListener("fetch", event => {
  if (event.request.method !== "GET" || new URL(event.request.url).origin !== self.location.origin) return;
  event.respondWith(caches.open(CACHE).then(async cache => {
    const cached = await cache.match(event.request);
    if (cached) return cached;
    const response = await fetch(event.request);
    if (response && response.ok) await cache.put(event.request, response.clone());
    return response;
  }));
});
