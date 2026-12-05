// Persistent "Install app" bar shown above the marketing nav.
//
// The marketing pages are controller-rendered, so the LiveView PwaInstall hook
// never mounts there. This module runs on every page from app.js, captures the
// browser's `beforeinstallprompt` event early and wires the sticky top bar:
// install -> native prompt (or a platform-appropriate hint), dismiss -> hide
// for this browser (localStorage), installed -> remove the bar.

const DISMISS_KEY = "vs:install-bar-dismissed"

let deferredPrompt = null
let installed = false

const isStandalone = () =>
  window.matchMedia("(display-mode: standalone)").matches ||
  window.navigator.standalone === true

const isIos = () =>
  /iphone|ipad|ipod/i.test(window.navigator.userAgent) &&
  window.navigator.standalone !== true

const showToast = (message) => {
  document.getElementById("vs-install-toast")?.remove()

  const toast = document.createElement("div")
  toast.id = "vs-install-toast"
  toast.textContent = message
  toast.className =
    "fixed inset-x-4 top-20 z-[80] mx-auto max-w-[420px] rounded-2xl bg-[#1E293B] px-4 py-3 text-center text-sm font-semibold text-white shadow-xl"
  document.body.appendChild(toast)
  window.setTimeout(() => toast.remove(), 4600)
}

const hideBar = (bar) => bar?.remove()

const removeBars = () => {
  document.querySelectorAll("[data-install-bar]").forEach((bar) => bar.remove())
}

window.addEventListener("beforeinstallprompt", (event) => {
  event.preventDefault()
  deferredPrompt = event
})

window.addEventListener("appinstalled", () => {
  deferredPrompt = null
  installed = true
  removeBars()
})

const setup = () => {
  const bar = document.querySelector("[data-install-bar]")
  if (!bar) return

  if (installed || isStandalone()) {
    removeBars()
    return
  }

  try {
    if (window.localStorage.getItem(DISMISS_KEY) === "1") {
      removeBars()
      return
    }
  } catch {
    // Private mode: show the bar, just don't persist the dismissal.
  }

  const installButton = bar.querySelector("[data-install]")
  const dismissButton = bar.querySelector("[data-dismiss]")

  installButton?.addEventListener("click", async () => {
    if (deferredPrompt) {
      deferredPrompt.prompt()
      const choice = await deferredPrompt.userChoice
      deferredPrompt = null

      if (choice?.outcome === "accepted") {
        hideBar(bar)
      } else {
        showToast("You can install any time from your browser menu.")
      }
      return
    }

    if (isIos()) {
      showToast("Tap Share, then “Add to Home Screen” to install Virtual Stage.")
      return
    }

    showToast("Open your browser menu and choose “Install app” or “Add to Home screen”.")
  })

  dismissButton?.addEventListener("click", () => {
    hideBar(bar)
    try {
      window.localStorage.setItem(DISMISS_KEY, "1")
    } catch {
      // Ignore storage failures (private browsing).
    }
  })
}

export default function setupInstallBar() {
  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", setup, {once: true})
  } else {
    setup()
  }
}
