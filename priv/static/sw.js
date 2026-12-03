/* Virtual Stage service worker.
 *
 * Strategy:
 *  - App shell (navigation requests): network first, cached shell as fallback.
 *  - Hashed static assets: cache first, then fill the cache from the network.
 *  - LiveView socket/poll traffic and non-GET requests are never intercepted.
 */
const CACHE_VERSION = "virtual-stage-v1"
const APP_SHELL = ["/", "/manifest.json", "/images/pwa-192.png", "/images/pwa-512.png"]

self.addEventListener("install", (event) => {
  event.waitUntil(
    caches
      .open(CACHE_VERSION)
      .then((cache) => cache.addAll(APP_SHELL))
      .then(() => self.skipWaiting())
      .catch(() => self.skipWaiting()),
  )
})

self.addEventListener("activate", (event) => {
  event.waitUntil(
    caches
      .keys()
      .then((keys) => Promise.all(keys.filter((key) => key !== CACHE_VERSION).map((key) => caches.delete(key))))
      .then(() => self.clients.claim()),
  )
})

self.addEventListener("fetch", (event) => {
  const request = event.request
  if (request.method !== "GET") return

  const url = new URL(request.url)
  if (url.origin !== self.location.origin) return
  if (url.pathname.startsWith("/live") || url.pathname.startsWith("/phoenix")) return

  if (request.mode === "navigate") {
    event.respondWith(
      fetch(request)
        .then((response) => {
          const copy = response.clone()
          caches.open(CACHE_VERSION).then((cache) => cache.put(request, copy))
          return response
        })
        .catch(() => caches.match(request).then((cached) => cached || caches.match("/"))),
    )
    return
  }

  event.respondWith(
    caches.match(request).then((cached) => {
      if (cached) return cached
      return fetch(request).then((response) => {
        if (response.ok && (url.pathname.startsWith("/assets/") || url.pathname.startsWith("/fonts/"))) {
          const copy = response.clone()
          caches.open(CACHE_VERSION).then((cache) => cache.put(request, copy))
        }
        return response
      })
    }),
  )
})

self.addEventListener("push", (event) => {
  let payload = {}
  try {
    payload = event.data ? event.data.json() : {}
  } catch (_error) {
    payload = {title: "Virtual Stage", body: event.data ? event.data.text() : "New match update"}
  }

  event.waitUntil(
    self.registration.showNotification(payload.title || "Virtual Stage", {
      body: payload.body || "You have a new match update",
      icon: "/images/pwa-192.png",
      badge: "/images/pwa-192.png",
      data: {url: payload.url || "/explore"},
      tag: payload.tag || "virtual-stage",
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
