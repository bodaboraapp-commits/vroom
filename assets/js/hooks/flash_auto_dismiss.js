// Auto-dismiss flash toasts after 3 seconds. LiveView can re-render the toast
// without remounting it, so only restart the timer when the message itself
// changes — a generic parent update must not keep the toast alive forever.
const DISMISS_AFTER_MS = 3000
const FADE_MS = 200

const FlashAutoDismiss = {
  mounted() {
    this.message = this.el.innerText
    this.scheduleDismiss()
  },

  updated() {
    const message = this.el.innerText

    if (message !== this.message) {
      this.message = message
      this.clearTimers()
      this.show()
      this.scheduleDismiss()
    }
  },

  destroyed() {
    this.clearTimers()
  },

  disconnected() {
    this.clearTimers()
  },

  clearTimers() {
    window.clearTimeout(this.hideTimer)
    window.clearTimeout(this.clearTimer)
  },

  show() {
    this.el.style.transition = "none"
    this.el.style.opacity = "1"
    this.el.style.transform = "translateY(0)"
  },

  scheduleDismiss() {
    this.hideTimer = window.setTimeout(() => {
      this.el.style.transition = `opacity ${FADE_MS}ms ease, transform ${FADE_MS}ms ease`
      this.el.style.opacity = "0"
      this.el.style.transform = "translateY(-4px)"

      this.clearTimer = window.setTimeout(() => {
        if (this.el.isConnected) {
          this.pushEvent("lv:clear-flash", {key: this.el.dataset.flashKind})
        }
      }, FADE_MS)
    }, DISMISS_AFTER_MS)
  },
}

export default FlashAutoDismiss
