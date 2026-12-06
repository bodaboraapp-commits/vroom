// PWA environment adapter.
//
// The installed app is the same full-feature web app: every route, LiveView,
// permission flow and payment screen is available. This module only tunes the
// presentation and caching hints so the same bundle stays usable on a 2G/3G
// connection or a 1-2GB Android device.
//
// It never hides a feature behind a device check. Slow-network and low-spec
// visitors still get booking, PIN, chat, KYC and payments; they get fewer
// decorative effects and a clearer connection status.

const LOW_END_MEMORY_GB = 2
const LOW_END_CPU = 4

function getConnection() {
  return navigator.connection || navigator.mozConnection || navigator.webkitConnection || null
}

function parseMemory() {
  const value = Number(navigator.deviceMemory)
  return Number.isFinite(value) && value > 0 ? value : null
}

function parseCpu() {
  const value = Number(navigator.hardwareConcurrency)
  return Number.isFinite(value) && value > 0 ? value : null
}

function readEnvironment() {
  const connection = getConnection()
  const saveData = connection?.saveData === true
  const effectiveType = connection?.effectiveType || ""
  const slowNetwork = saveData || ["slow-2g", "2g", "3g"].includes(effectiveType)
  const memory = parseMemory()
  const cpu = parseCpu()
  const lowEnd = (memory !== null && memory <= LOW_END_MEMORY_GB) || (cpu !== null && cpu <= LOW_END_CPU)
  const reducedMotion = window.matchMedia?.("(prefers-reduced-motion: reduce)").matches === true

  return {
    saveData,
    effectiveType,
    slowNetwork,
    lowEnd,
    reducedMotion,
    memory,
    cpu,
  }
}

let banner = null
let bannerTimer = null

function ensureBanner() {
  if (banner) return banner

  banner = document.createElement("div")
  banner.id = "pwa-connection-banner"
  banner.className = "pwa-connection-banner"
  banner.setAttribute("role", "status")
  banner.setAttribute("aria-live", "polite")
  banner.hidden = true

  const dot = document.createElement("span")
  dot.className = "pwa-connection-dot"
  dot.setAttribute("aria-hidden", "true")

  const message = document.createElement("span")
  message.className = "pwa-connection-message"
  message.dataset.pwaConnectionMessage = ""

  const retry = document.createElement("button")
  retry.type = "button"
  retry.className = "pwa-connection-retry"
  retry.textContent = "Retry"
  retry.addEventListener("click", () => {
    if (navigator.onLine) window.location.reload()
  })

  banner.append(dot, message, retry)
  document.body.appendChild(banner)
  return banner
}

function showBanner(message, tone, autoHideMs) {
  const el = ensureBanner()
  const text = el.querySelector("[data-pwa-connection-message]")
  if (text) text.textContent = message
  el.dataset.tone = tone
  el.hidden = false

  clearTimeout(bannerTimer)
  if (autoHideMs) bannerTimer = window.setTimeout(() => { el.hidden = true }, autoHideMs)
}

function hideBanner() {
  clearTimeout(bannerTimer)
  if (banner) banner.hidden = true
}

function updateConnectionBanner(environment) {
  if (!navigator.onLine) {
    showBanner("You are offline. Cached screens are available; changes resume when you reconnect.", "offline")
    return
  }

  hideBanner()

  if (environment.slowNetwork) {
    showBanner("Slow connection: data saver is on. Core booking, PIN and chat still work.", "slow", 7000)
  }
}

function markLazyImages(environment) {
  if (!environment.slowNetwork && !environment.lowEnd) return

  document.querySelectorAll("img:not([loading])").forEach((image) => {
    image.loading = "lazy"
    image.decoding = "async"
  })
}

function applyEnvironment(environment) {
  const root = document.documentElement
  root.dataset.network = environment.slowNetwork ? "slow" : "fast"
  root.dataset.saveData = environment.saveData ? "true" : "false"
  root.dataset.device = environment.lowEnd ? "low-end" : "standard"
  root.dataset.motion = environment.reducedMotion ? "reduced" : "full"

  markLazyImages(environment)
  updateConnectionBanner(environment)

  window.vroomPwa = {
    ...environment,
    isLowNetwork: () => {
      const current = readEnvironment()
      return current.slowNetwork
    },
    refresh: () => applyEnvironment(readEnvironment()),
  }

  window.dispatchEvent(new CustomEvent("vroom:environment", {detail: environment}))
}

export function setupPwaEnvironment() {
  if (typeof window === "undefined") return

  applyEnvironment(readEnvironment())

  window.addEventListener("online", () => {
    const environment = readEnvironment()
    applyEnvironment(environment)
    showBanner("Back online. Your ride is syncing.", "online", 2500)
  })

  window.addEventListener("offline", () => {
    applyEnvironment(readEnvironment())
  })

  const connection = getConnection()
  connection?.addEventListener?.("change", () => applyEnvironment(readEnvironment()))

  window.matchMedia?.("(prefers-reduced-motion: reduce)")?.addEventListener?.("change", () => {
    applyEnvironment(readEnvironment())
  })

  document.addEventListener("visibilitychange", () => {
    if (document.visibilityState === "visible") applyEnvironment(readEnvironment())
  })
}
