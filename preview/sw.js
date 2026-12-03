const CACHE_PREFIX = "torro-bah-vdc-preview-";
const CACHE = CACHE_PREFIX + "v59";
const LEGACY_CACHE = null;
const FILES = [
  "./", "./index.html", "./styles-v56.css", "./styles.css?v=50", "./app.js?v=50", "./app-v67.js", "./config.js?v=50",
  "./manifest.webmanifest", "./assets/torro-bah-vdc-icon.svg"
];

self.addEventListener("install", event => {
  event.waitUntil(
    caches.open(CACHE)
      .then(cache => cache.addAll(FILES))
      .then(() => self.skipWaiting())
  );
});

self.addEventListener("activate", event => {
  event.waitUntil(
    caches.keys()
      .then(keys => Promise.all(keys
        .filter(key => key !== CACHE && key.startsWith(CACHE_PREFIX))
        .map(key => caches.delete(key))))
      .then(() => self.clients.claim())
  );
});

self.addEventListener("fetch", event => {
  if (event.request.method !== "GET") return;
  if (new URL(event.request.url).origin !== self.location.origin) return;

  event.respondWith(
    caches.open(CACHE).then(async cache => {
      const cached = await cache.match(event.request);
      if (cached) return cached;
      try {
        const response = await fetch(event.request);
        if (response && response.ok) await cache.put(event.request, response.clone());
        return response;
      } catch {
        return (await cache.match("./index.html")) || Response.error();
      }
    })
  );
});
