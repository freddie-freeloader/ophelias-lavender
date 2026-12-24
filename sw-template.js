// Keeps the app on the device, so it opens while the Mac sleeps (OML0076).
// `release` fills in the two placeholders and writes site/sw.js. A new release
// is fetched in the background and is what opens the next time.
const CACHE = "mental-log-__VERSION__";
const FILES = __FILES__;

self.addEventListener("install", (event) => {
  self.skipWaiting();
  event.waitUntil(
    // All or nothing: a half-fetched release leaves the old copy in place.
    caches.open(CACHE).then((cache) => cache.addAll(FILES.map((file) => new Request(file, { cache: "no-cache" })))),
  );
});

self.addEventListener("activate", (event) => {
  event.waitUntil(
    caches
      .keys()
      .then((names) => Promise.all(names.filter((name) => name.startsWith("mental-log-") && name !== CACHE).map((name) => caches.delete(name))))
      .then(() => self.clients.claim()),
  );
});

// The app's own files come from the copy. The garden always comes from the Mac.
self.addEventListener("fetch", (event) => {
  const url = new URL(event.request.url);
  if (event.request.method !== "GET" || url.origin !== location.origin || url.pathname === "/garden") return;
  event.respondWith(
    caches
      .open(CACHE)
      .then((cache) => cache.match(event.request, { ignoreSearch: event.request.mode === "navigate" }))
      .then((kept) => kept ?? fetch(event.request)),
  );
});
