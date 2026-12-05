// Controller-rendered flash toasts cannot use LiveView hooks, so a small
// global timer applies the same drop-down / hold / retract-up behaviour.
const DISMISS_AFTER_MS = 3000
const RETRACT_MS = 320

const setup = () => {
  document.querySelectorAll("[data-flash-auto-dismiss]").forEach((el) => {
    if (el.dataset.flashTimerStarted === "true") return
    el.dataset.flashTimerStarted = "true"

    window.setTimeout(() => {
      if (!el.isConnected) return
      el.classList.add("flash-out")

      window.setTimeout(() => {
        if (el.isConnected) el.remove()
      }, RETRACT_MS)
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
