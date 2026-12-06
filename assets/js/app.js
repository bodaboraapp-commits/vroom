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
import GoogleMap from "./hooks/google_map"
import ChatScroll from "./hooks/chat_scroll"
import PwaInstall from "./hooks/pwa_install"
import EcoShare from "./hooks/eco_share"
import TrackingShare from "./hooks/tracking_share"
import FirebaseLogin from "./hooks/firebase_login"
import FlashAutoDismiss from "./hooks/flash_auto_dismiss"
import setupFlashAutoDismiss from "./flash_auto_dismiss"
import {setupPwaEnvironment} from "./pwa_environment"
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
    GoogleMap,
    ChatScroll,
    PwaInstall,
    EcoShare,
    TrackingShare,
    FirebaseLogin,
    FlashAutoDismiss,
  },
})

const themeColor = document.querySelector("meta[name='theme-color']")?.content || "#0284C7"
topbar.config({barColors: {0: themeColor}, shadowColor: "rgba(62, 76, 94, 0.25)"})
window.addEventListener("phx:page-loading-start", () => topbar.show(120))
window.addEventListener("phx:page-loading-stop", () => topbar.hide())

// Immediate press feedback before the LiveView round-trip finishes. This is
// deliberately passive and adds no event handlers to individual buttons.
const tapTargetSelector =
  "button, a[href], [phx-click], [role='button'], input[type='submit'], input[type='button']"
let pressedTap = null
let pressedTapTimer = null

function clearPressedTap() {
  if (pressedTap) pressedTap.classList.remove("tap-pressed")
  pressedTap = null
  clearTimeout(pressedTapTimer)
}

document.addEventListener(
  "pointerdown",
  (event) => {
    const target = event.target.closest(tapTargetSelector)
    if (!target || target.hasAttribute("disabled")) return
    clearPressedTap()
    pressedTap = target
    target.classList.add("tap-pressed")
  },
  {passive: true},
)

document.addEventListener("pointerup", clearPressedTap, {passive: true})
document.addEventListener("pointercancel", clearPressedTap, {passive: true})
document.addEventListener("pointerleave", clearPressedTap, {passive: true})
window.addEventListener("blur", clearPressedTap)
liveSocket.connect()
window.liveSocket = liveSocket

// PWA environment: low-network/low-spec presentation hints and an offline banner.
setupPwaEnvironment()

// Persistent install bar above the marketing nav (controller-rendered pages).
setupInstallBar()

// Auto-dismiss controller-rendered flash toasts after 3 seconds.
setupFlashAutoDismiss()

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
