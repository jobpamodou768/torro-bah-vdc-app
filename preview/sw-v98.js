const CACHE_PREFIX = "torro-bah-vdc-preview-";
const CACHE = CACHE_PREFIX + "v131";
const FILES = [
  "./", "./index.html", "./styles-v60.css", "./research-module.css?v=3",
  "./app-v80.js?v=131", "./research-module.js?v=17", "./research-calculation-receipts.js?v=1", "./config-v51.js",
  "./qrcode-generator.js", "./qr-canvas-adapter.js",
  "./manifest.webmanifest", "./assets/torro-bah-vdc-icon.svg"
];
// Cache only the exact, versioned static assets listed above. Never cache
// arbitrary same-origin GET responses such as authenticated app/API data.
const STATIC_ASSET_URLS = new Set(FILES.map(path => new URL(path, self.location.href).href));
self.addEventListener("install", event => event.waitUntil(
  caches.open(CACHE).then(cache => cache.addAll(FILES)).then(() => self.skipWaiting())
));
self.addEventListener("activate", event => event.waitUntil(
  caches.keys().then(keys => Promise.all(keys
    .filter(key => key.startsWith(CACHE_PREFIX) && key !== CACHE)
    .map(key => caches.delete(key)))).then(() => self.clients.claim())
));
self.addEventListener("fetch", event => {
  const requestUrl = new URL(event.request.url);
  if (event.request.method !== "GET" || requestUrl.origin !== self.location.origin
      || !STATIC_ASSET_URLS.has(requestUrl.href)) return;
  event.respondWith(caches.open(CACHE).then(async cache => {
    const cached = await cache.match(event.request);
    if (cached) return cached;
    const response = await fetch(event.request);
    if (response && response.ok) await cache.put(event.request, response.clone());
    return response;
  }));
});
