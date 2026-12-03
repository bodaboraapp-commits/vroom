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
  },
})

topbar.config({barColors: {0: "#6EC6E2"}, shadowColor: "rgba(62, 76, 94, 0.25)"})
window.addEventListener("phx:page-loading-start", () => topbar.show(250))
window.addEventListener("phx:page-loading-stop", () => topbar.hide())

liveSocket.connect()
window.liveSocket = liveSocket

// PWA: register the service worker in production builds only; in development it
// would cache stale assets between reloads.
if (process.env.NODE_ENV !== "development" && "serviceWorker" in navigator) {
  window.addEventListener("load", () => {
    navigator.serviceWorker.register("/sw.js").catch(() => {})
  })
}
