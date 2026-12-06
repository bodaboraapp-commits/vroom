/* Vroom PWA service worker.
 *
 * The installed PWA is the same full-feature web app: every route, LiveView,
 * payment, KYC and permission flow is reachable online. The worker only makes
 * the shell resilient on low-bandwidth / intermittent connections.
 *
 * Strategy:
 *  - Public app shell: small precache (offline page, manifest, icons).
 *  - Navigation: network first. Public pages may be cached; authenticated
 *    pages are never written to CacheStorage because they can contain PII.
 *  - Digested static assets: cache-first (immutable).
 *  - Fonts/images: cache-first with a background refresh and a size cap.
 *  - LiveView transports and all non-GET requests are never intercepted.
 */

const CACHE_VERSION = "virtual-stage-v8"
const MAX_STATIC_BYTES = 1_200_000
const PUBLIC_NAV_PREFIXES = ["/", "/login", "/terms", "/privacy", "/preview"]

const APP_SHELL = [
  "/offline.html",
  "/manifest.json",
  "/images/pwa-192.png",
  "/images/pwa-512.png",
  "/images/pwa-maskable-512.png",
  "/images/apple-touch-icon.png",
  "/images/favicon-64.png",
]

const NEVER_CACHE_PREFIXES = [
  "/live",
  "/phoenix",
  "/auth",
  "/admin",
  "/verifications",
  "/driver-photo",
  "/api",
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
  if (event.data === "CLEAR_CACHES") {
    event.waitUntil(caches.keys().then((keys) => Promise.all(keys.map((key) => caches.delete(key)))))
  }
})

function isNeverCacheable(url) {
  return NEVER_CACHE_PREFIXES.some((prefix) => url.pathname.startsWith(prefix))
}

function isPublicNavigation(url) {
  return PUBLIC_NAV_PREFIXES.some(
    (prefix) => url.pathname === prefix || url.pathname.startsWith(`${prefix}/`),
  )
}

function cacheableResponse(response) {
  if (!response || !response.ok) return false
  if (response.type === "opaque" || response.type === "opaqueredirect") return false
  if (response.headers.get("set-cookie")) return false
  if ((response.headers.get("cache-control") || "").includes("no-store")) return false

  const length = Number(response.headers.get("content-length") || 0)
  if (Number.isFinite(length) && length > MAX_STATIC_BYTES) return false

  return true
}

function cachePut(request, response) {
  if (!cacheableResponse(response)) return response

  const copy = response.clone()
  caches
    .open(CACHE_VERSION)
    .then((cache) => cache.put(request, copy))
    .catch(() => {})

  return response
}

async function cachedOrOffline(request) {
  const cached = await caches.match(request)
  return cached || (await caches.match("/offline.html")) || (await caches.match("/"))
}

self.addEventListener("fetch", (event) => {
  const request = event.request
  if (request.method !== "GET") return
  if (request.headers.get("range")) return

  const url = new URL(request.url)
  if (url.origin !== self.location.origin) return
  if (isNeverCacheable(url)) return

  if (request.mode === "navigate") {
    event.respondWith(
      fetch(request)
        .then((response) => {
          if (response.ok && isPublicNavigation(url)) cachePut(request, response)
          return response
        })
        .catch(() => cachedOrOffline(request)),
    )
    return
  }

  if (url.pathname.startsWith("/assets/")) {
    const immutable = /[-.][0-9a-f]{8,}\.(js|css)$/.test(url.pathname)

    if (immutable) {
      event.respondWith(
        caches.match(request).then((cached) => {
          if (cached) return cached
          return fetch(request).then((response) => cachePut(request, response))
        }),
      )
      return
    }

    // Unversioned entrypoints (app.js / app.css): prefer the network so a
    // deploy is picked up promptly, but keep the last copy for offline use.
    event.respondWith(
      fetch(request)
        .then((response) => cachePut(request, response))
        .catch(() => caches.match(request)),
    )
    return
  }

  if (url.pathname.startsWith("/fonts/") || url.pathname.startsWith("/images/")) {
    event.respondWith(
      caches.match(request).then((cached) => {
        const network = fetch(request)
          .then((response) => cachePut(request, response))
          .catch(() => null)

        if (cached) {
          event.waitUntil(network)
          return cached
        }

        return network.then((response) => response || caches.match(request))
      }),
    )
    return
  }

  event.respondWith(
    fetch(request)
      .then((response) => cachePut(request, response))
      .catch(() => caches.match(request)),
  )
})

self.addEventListener("push", (event) => {
  let payload = {}

  try {
    payload = event.data ? event.data.json() : {}
  } catch (_error) {
    payload = {
      title: "Vroom",
      body: event.data ? event.data.text() : "New match update",
    }
  }

  event.waitUntil(
    self.registration.showNotification(payload.title || "Vroom", {
      body: payload.body || "You have a new match update",
      icon: "/images/pwa-192.png",
      badge: "/images/pwa-192.png",
      data: {url: payload.url || "/explore"},
      tag: payload.tag || "vroom",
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
