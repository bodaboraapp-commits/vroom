// Dead-view (controller-rendered) flash toasts cannot use LiveView hooks, so a
// small global timer auto-dismisses them after 3 seconds. LiveView toasts are
// handled by the FlashAutoDismiss hook, which also clears the server flash.
const DISMISS_AFTER_MS = 3000
const FADE_MS = 200

const setup = () => {
  document.querySelectorAll("[data-flash-auto-dismiss]").forEach((el) => {
    if (el.dataset.flashTimerStarted === "true") return
    el.dataset.flashTimerStarted = "true"

    window.setTimeout(() => {
      if (!el.isConnected) return

      el.style.transition = `opacity ${FADE_MS}ms ease, transform ${FADE_MS}ms ease`
      el.style.opacity = "0"
      el.style.transform = "translateY(-4px)"

      window.setTimeout(() => {
        if (el.isConnected) el.remove()
      }, FADE_MS)
    }, DISMISS_AFTER_MS)
  })
}

export default function setupFlashAutoDismiss() {
  if (document.readyState === "loading") {
    document.addEventListener("DOMContentLoaded", setup)
  } else {
    setup()
  }

  document.addEventListener("phx:page-loading-stop", setup)
}
