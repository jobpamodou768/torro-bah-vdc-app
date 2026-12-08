const CACHE_PREFIX = "torro-bah-vdc-preview-";
const CACHE = CACHE_PREFIX + "v110";
const FILES = [
  "./", "./index.html", "./styles-v60.css", "./app-v80.js", "./config-v51.js",
  "./qrcode-generator.js", "./qr-canvas-adapter.js",
  "./research-v1.js", "./research-v1.css", "./research-crypto-v1.mjs", "./research-key-vault-v1.mjs",
  "./manifest.webmanifest", "./assets/torro-bah-vdc-icon.svg"
];
const STATIC_PATHS = new Set(FILES.map(path => new URL(path, self.location.href).pathname));

self.addEventListener("install", event => event.waitUntil(
  caches.open(CACHE).then(cache => cache.addAll(FILES)).then(() => self.skipWaiting())
));

self.addEventListener("activate", event => event.waitUntil(
  caches.keys().then(keys => Promise.all(keys
    .filter(key => key.startsWith(CACHE_PREFIX) && key !== CACHE)
    .map(key => caches.delete(key)))).then(() => self.clients.claim())
));

self.addEventListener("fetch", event => {
  const request = event.request;
  if (request.method !== "GET") return;
  const url = new URL(request.url);
  if (url.origin !== self.location.origin) return;

  // Runtime cache is limited to known static assets. Unknown same-origin
  // routes, including future authenticated/API routes, always bypass Cache Storage.
  if (!STATIC_PATHS.has(url.pathname)) return;

  event.respondWith(caches.open(CACHE).then(async cache => {
    const cached = await cache.match(request);
    if (cached) return cached;
    const response = await fetch(request);
    if (response && response.ok) await cache.put(request, response.clone());
    return response;
  }));
});
