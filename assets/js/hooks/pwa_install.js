// PWA install prompt.
//
// Chrome/Edge fire `beforeinstallprompt` when the app is installable (valid
// manifest + service worker + HTTPS/localhost). We stash the event and reveal a
// native-feeling install pill; clicking it opens the browser prompt exactly
// once. When already installed (standalone display mode) nothing is shown.
const PwaInstall = {
  mounted() {
    this.deferredPrompt = null
    this.button = this.el.querySelector("[data-install]")

    this.isStandalone =
      window.matchMedia("(display-mode: standalone)").matches ||
      window.navigator.standalone === true

    if (this.isStandalone) {
      this.el.remove()
      return
    }

    this.onBeforeInstall = (event) => {
      event.preventDefault()
      this.deferredPrompt = event
      this.el.hidden = false

      requestAnimationFrame(() => {
        this.el.classList.remove("translate-y-4", "opacity-0")
        this.el.classList.add("translate-y-0", "opacity-100")
      })
    }

    this.onInstalled = () => {
      this.deferredPrompt = null
      this.el.remove()
    }

    this.onClick = async () => {
      if (this.iosHint) {
        this.toast("Tap Share, then Add to Home Screen to install Virtual Stage.")
        return
      }

      if (!this.deferredPrompt) return
      this.deferredPrompt.prompt()
      const choice = await this.deferredPrompt.userChoice
      this.deferredPrompt = null

      if (choice && choice.outcome === "accepted") {
        this.el.remove()
      }
    }

    window.addEventListener("beforeinstallprompt", this.onBeforeInstall)
    window.addEventListener("appinstalled", this.onInstalled)
    this.el.addEventListener("click", this.onClick)

    // iOS Safari does not support beforeinstallprompt; show a compact hint
    // after the first visit so users know they can "Add to Home Screen".
    this.iosHint =
      /iphone|ipad|ipod/i.test(window.navigator.userAgent) &&
      window.navigator.standalone !== true

    if (this.iosHint) {
      this.el.hidden = false
      requestAnimationFrame(() => {
        this.el.classList.remove("translate-y-4", "opacity-0")
        this.el.classList.add("translate-y-0", "opacity-100")
      })
    }
  },

  toast(message) {
    const existing = document.getElementById("vs-pwa-toast")
    if (existing) existing.remove()

    const toast = document.createElement("div")
    toast.id = "vs-pwa-toast"
    toast.textContent = message
    toast.className =
      "fixed inset-x-4 top-4 z-[70] mx-auto max-w-[398px] rounded-2xl bg-[#1E293B] px-4 py-3 text-center text-sm font-semibold text-white shadow-xl"
    document.body.appendChild(toast)
    setTimeout(() => toast.remove(), 4200)
  },

  destroyed() {
    window.removeEventListener("beforeinstallprompt", this.onBeforeInstall)
    window.removeEventListener("appinstalled", this.onInstalled)
    this.el.removeEventListener("click", this.onClick)
  },
}

export default PwaInstall
