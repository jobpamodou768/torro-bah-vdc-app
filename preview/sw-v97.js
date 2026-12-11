const CACHE_PREFIX = "torro-bah-vdc-preview-";
const CACHE = CACHE_PREFIX + "v136";
const FILES = [
  "./", "./index.html", "./styles-v60.css", "./research-module.css?v=5",
  "./app-v80.js", "./research-module.js?v=21", "./config-v51.js",
  "./qrcode-generator.js", "./qr-canvas-adapter.js",
  "./research-offline-queue.mjs", "./research-device-crypto.mjs",
  "./research-device-workspace.js?v=1", "./research-offline-workspace.js?v=1", "./research-device-sync.mjs",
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
