// Shares the private live-ride tracking URL via Web Share, with clipboard fallback.
const TrackingShare = {
  mounted() {
    const button = this.el.querySelector("[data-share]")
    if (!button) return

    const context = this
    const original = button.textContent
    let resetTimer = null
    const url = new URL(context.el.dataset.trackUrl, window.location.origin).href

    const flash = (label) => {
      button.textContent = label
      if (resetTimer) clearTimeout(resetTimer)
      resetTimer = setTimeout(() => {
        button.textContent = original
      }, 2200)
    }

    const copy = async () => {
      try {
        if (navigator.clipboard && window.isSecureContext) {
          await navigator.clipboard.writeText(url)
          return true
        }
      } catch (_e) {
        // fall through
      }

      try {
        const area = document.createElement("textarea")
        area.value = url
        area.setAttribute("readonly", "")
        area.style.position = "fixed"
        area.style.opacity = "0"
        document.body.appendChild(area)
        area.select()
        const ok = document.execCommand("copy")
        document.body.removeChild(area)
        return ok
      } catch (_e) {
        return false
      }
    }

    button.addEventListener("click", async () => {
      if (navigator.share) {
        try {
          await navigator.share({
            title: "Vroom live ride",
            text: "Follow my live Vroom ride",
            url
          })
          flash("Shared!")
          return
        } catch (error) {
          if (error && error.name === "AbortError") return
        }
      }

      flash((await copy()) ? "Copied!" : "Copy failed")
    })
  }
}

export default TrackingShare
