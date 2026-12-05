// LiveView flash toasts drop down from the top notification area, stay for
// 3 seconds, then retract up before the server flash is cleared.
const DISMISS_AFTER_MS = 3000
const RETRACT_MS = 320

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
      this.replay()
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

  replay() {
    this.el.classList.remove("flash-out")
    this.el.style.animation = "none"
    void this.el.offsetWidth
    this.el.style.animation = ""
  },

  scheduleDismiss() {
    this.hideTimer = window.setTimeout(() => {
      this.el.classList.add("flash-out")

      this.clearTimer = window.setTimeout(() => {
        if (this.el.isConnected) {
          this.pushEvent("lv:clear-flash", {key: this.el.dataset.flashKind})
        }
      }, RETRACT_MS)
    }, DISMISS_AFTER_MS)
  },
}

export default FlashAutoDismiss
