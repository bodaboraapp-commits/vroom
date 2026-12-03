// Web Share API for the post-trip Green Receipt, with a clipboard fallback.
// The server renders the pre-formatted, PII-free share text in data-share-text.
const EcoShare = {
  mounted() {
    const button = this.el.querySelector("[data-share]")
    if (!button) return

    const text = this.el.dataset.shareText || ""
    const original = button.textContent
    let resetTimer = null

    const flashLabel = (label) => {
      button.textContent = label
      if (resetTimer) clearTimeout(resetTimer)
      resetTimer = setTimeout(() => {
        button.textContent = original
      }, 2200)
    }

    const copy = async (value) => {
      try {
        if (navigator.clipboard && window.isSecureContext) {
          await navigator.clipboard.writeText(value)
          return true
        }
      } catch (_e) {
        // fall through to the legacy path
      }

      try {
        const area = document.createElement("textarea")
        area.value = value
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
            title: "My Virtual Stage eco-impact",
            text
          })
          flashLabel("Shared!")
          return
        } catch (error) {
          if (error && error.name === "AbortError") return
        }
      }

      const copied = await copy(text)
      flashLabel(copied ? "Copied!" : "Copy failed")
    })
  }
}

export default EcoShare
