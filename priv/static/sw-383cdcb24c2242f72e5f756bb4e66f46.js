/* Virtual Stage service worker.
 *
 * Strategy (safe for both development and production):
 *  - App shell / navigation requests: network first, cached copy or the branded
 *    offline page as fallback.
 *  - Static assets & fonts: network first with a runtime cache fallback, so a
 *    rebuilt CSS/JS bundle is never stale while offline support still works.
 *  - LiveView socket/poll traffic and non-GET requests are never intercepted.
 */
const CACHE_VERSION = "virtual-stage-v7"
const APP_SHELL = [
  "/login",
  "/offline.html",
  "/manifest.json",
  "/images/pwa-192.png",
  "/images/pwa-512.png",
  "/images/apple-touch-icon.png",
]

self.addEventListener("install", (event) => {
  event.waitUntil(
    caches
      .open(CACHE_VERSION)
      .then((cache) =>
        Promise.allSettled(APP_SHELL.map((path) => cache.add(new Request(path, {cache: "reload"})))),
      )
      .then(() => self.skipWaiting())
      .catch(() => self.skipWaiting()),
  )
})

self.addEventListener("activate", (event) => {
  event.waitUntil(
    caches
      .keys()
      .then((keys) =>
        Promise.all(keys.filter((key) => key !== CACHE_VERSION).map((key) => caches.delete(key))),
      )
      .then(() => self.clients.claim()),
  )
})

self.addEventListener("message", (event) => {
  if (event.data === "SKIP_WAITING") self.skipWaiting()
})

function cachePut(request, response) {
  if (!response || !response.ok) return response
  const copy = response.clone()
  caches.open(CACHE_VERSION).then((cache) => cache.put(request, copy))
  return response
}

self.addEventListener("fetch", (event) => {
  const request = event.request
  if (request.method !== "GET") return

  const url = new URL(request.url)
  if (url.origin !== self.location.origin) return
  if (url.pathname.startsWith("/live") || url.pathname.startsWith("/phoenix")) return

  if (request.mode === "navigate") {
    event.respondWith(
      fetch(request)
        .then((response) => cachePut(request, response))
        .catch(() =>
          caches
            .match(request)
            .then((cached) => cached || caches.match("/login") || caches.match("/offline.html")),
        ),
    )
    return
  }

  if (
    url.pathname.startsWith("/assets/") ||
    url.pathname.startsWith("/fonts/") ||
    url.pathname.startsWith("/images/")
  ) {
    // Digested assets are immutable and can be cache-first. The app.js and
    // app.css entrypoints are unversioned, so always prefer the network to
    // avoid pinning an old bundle after a deploy.
    const immutable = /[-.][0-9a-f]{8,}\.(js|css)$/.test(url.pathname)

    if (immutable) {
      const network = fetch(request)
        .then((response) => cachePut(request, response))
        .catch(() => null)

      event.respondWith(caches.match(request).then((cached) => cached || network))
      event.waitUntil(network)
    } else {
      event.respondWith(
        fetch(request)
          .then((response) => cachePut(request, response))
          .catch(() => caches.match(request)),
      )
    }
    return
  }

  event.respondWith(caches.match(request).then((cached) => cached || fetch(request)))
})

self.addEventListener("push", (event) => {
  let payload = {}

  try {
    payload = event.data ? event.data.json() : {}
  } catch (_error) {
    payload = {
      title: "Virtual Stage",
      body: event.data ? event.data.text() : "New match update",
    }
  }

  event.waitUntil(
    self.registration.showNotification(payload.title || "Virtual Stage", {
      body: payload.body || "You have a new match update",
      icon: "/images/pwa-192.png",
      badge: "/images/pwa-192.png",
      data: {url: payload.url || "/explore"},
      tag: payload.tag || "virtual-stage",
      renotify: true,
    }),
  )
})

self.addEventListener("notificationclick", (event) => {
  event.notification.close()
  const target = event.notification.data?.url || "/explore"

  event.waitUntil(
    self.clients.matchAll({type: "window", includeUncontrolled: true}).then((clients) => {
      for (const client of clients) {
        if (client.url.includes(target) && "focus" in client) return client.focus()
      }
      return self.clients.openWindow(target)
    }),
  )
})
