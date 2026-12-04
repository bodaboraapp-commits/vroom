// Virtual Stage PWA entry point.
//
// Includes phoenix_html for method=PUT/DELETE in forms, then boots the
// LiveSocket with the application hooks. The service worker registration keeps
// the app shell available on a flaky commuter connection.

import "phoenix_html"
import {Socket} from "phoenix"
import {LiveSocket} from "phoenix_live_view"
import {hooks as colocatedHooks} from "phoenix-colocated/virtual_stage"
import topbar from "../vendor/topbar"

import SwipeCard from "./hooks/swipe_card"
import PochiCopy from "./hooks/pochi_copy"
import GeoShare from "./hooks/geo_share"
import PushSubscribe from "./hooks/push_subscribe"
import PlacesPicker from "./hooks/places_picker"
import ChatScroll from "./hooks/chat_scroll"
import PwaInstall from "./hooks/pwa_install"
import EcoShare from "./hooks/eco_share"
import FirebaseLogin from "./hooks/firebase_login"
import setupInstallBar from "./install_bar"

const csrfToken = document.querySelector("meta[name='csrf-token']").getAttribute("content")

const liveSocket = new LiveSocket("/live", Socket, {
  longPollFallbackMs: 2500,
  params: {_csrf_token: csrfToken},
  hooks: {
    ...colocatedHooks,
    SwipeCard,
    PochiCopy,
    GeoShare,
    PushSubscribe,
    PlacesPicker,
    ChatScroll,
    PwaInstall,
    EcoShare,
    FirebaseLogin,
  },
})

const themeColor = document.querySelector("meta[name='theme-color']")?.content || "#0284C7"
topbar.config({barColors: {0: themeColor}, shadowColor: "rgba(62, 76, 94, 0.25)"})
window.addEventListener("phx:page-loading-start", () => topbar.show(250))
window.addEventListener("phx:page-loading-stop", () => topbar.hide())

liveSocket.connect()
window.liveSocket = liveSocket

// Persistent install bar above the marketing nav (controller-rendered pages).
setupInstallBar()

// PWA: register the service worker on every origin that supports it, including
// localhost, so the installable app shell, offline fallback and web push work in
// development too. The worker itself uses network-first caching so fresh
// LiveView assets are never stale after a rebuild.
if ("serviceWorker" in navigator) {
  window.addEventListener("load", () => {
    navigator.serviceWorker
      .register("/sw.js", {updateViaCache: "none"})
      .then((registration) => registration.update().catch(() => {}))
      .catch(() => {})
  })
}
