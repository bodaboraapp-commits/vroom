// Firebase phone sign-in for the production rider login.
//
// The Firebase Web SDK verifies the phone number with Google and returns an ID
// token. The token is sent to the LiveView, which verifies it server-side before
// creating a session; this hook never decides which account is trusted.
//
// Firebase is loaded lazily on the first tap so the commuter app shell and ride
// screens never download the auth SDK during normal navigation.

let firebasePromise = null

function loadFirebase() {
  if (!firebasePromise) {
    firebasePromise = Promise.all([import("firebase/app"), import("firebase/auth")]).then(
      ([app, auth]) => ({...app, ...auth}),
    )
  }
  return firebasePromise
}

const normalizePhone = (raw) => {
  const digits = (raw || "").replace(/[^\d+]/g, "")
  if (digits.startsWith("+254") && digits.length === 13) return digits
  if (digits.startsWith("254") && digits.length === 12) return `+${digits}`
  if (digits.startsWith("0") && digits.length === 10) return `+254${digits.slice(1)}`
  if (digits.startsWith("7") && digits.length === 9) return `+254${digits}`
  if (digits.startsWith("1") && digits.length === 9) return `+254${digits}`
  return `+254${digits.replace(/^0/, "")}`
}

const FirebaseLogin = {
  mounted() {
    this.config = JSON.parse(this.el.dataset.firebaseConfig)
    this.firebase = null
    this.app = null
    this.auth = null
    this.recaptcha = null
    this.confirmation = null
    this.visibleCaptchaTried = false

    this.phoneStep = this.el.querySelector("[data-firebase-step='phone']")
    this.otpStep = this.el.querySelector("[data-firebase-step='otp']")
    this.phoneInput = this.el.querySelector("[data-firebase-phone]")
    this.codeInput = this.el.querySelector("[data-firebase-code]")
    this.phoneLabel = this.el.querySelector("[data-firebase-phone-label]")
    this.errorEls = [...this.el.querySelectorAll("[data-firebase-error]")]
    this.statusEl = this.el.querySelector("[data-firebase-status]")
    this.agreeInput = this.el.querySelector("[data-firebase-agree]")
    this.sendButton = this.el.querySelector("[data-firebase-send]")

    this.onSend = () => this.sendCode()
    this.onVerify = () => this.verifyCode()
    this.onCodeInput = () => {
      const digits = (this.codeInput?.value || "").replace(/[^0-9]/g, "").slice(0, 6)
      if (this.codeInput) this.codeInput.value = digits
      if (digits.length === 6 && !this.verifying) this.verifyCode()
    }
    this.verifying = false
    this.onChangePhone = () => this.showPhone()
    this.onSms = () => {
      if (this.agreeInput && !this.agreeInput.checked) {
        this.setError("Please agree to the travel terms to continue.")
        this.agreeInput.focus()
        return
      }
      this.pushEvent("use_sms", {phone: this.phoneInput?.value || "", accepted: true})
    }
    this.onAgree = () => {
      this.setError("")
      this.updateSendButton()
    }

    this.el.querySelector("[data-firebase-send]")?.addEventListener("click", this.onSend)
    this.el.querySelector("[data-firebase-verify]")?.addEventListener("click", this.onVerify)
    this.codeInput?.addEventListener("input", this.onCodeInput)
    this.el
      .querySelector("[data-firebase-change-phone]")
      ?.addEventListener("click", this.onChangePhone)
    this.el.querySelector("[data-firebase-sms]")?.addEventListener("click", this.onSms)
    this.agreeInput?.addEventListener("change", this.onAgree)
    this.updateSendButton()

    this.handleEvent("firebase_error", ({ message }) => {
      this.setError(message || "Sign in failed. Try again.")
      this.setBusy(false)
    })
  },

  updateSendButton() {
    if (this.sendButton) this.sendButton.disabled = !(this.agreeInput?.checked ?? false)
  },

  async sendCode() {
    if (this.agreeInput && !this.agreeInput.checked) {
      this.setError("Please agree to the travel terms to continue.")
      this.agreeInput.focus()
      return
    }
    this.setError("")
    this.setBusy(true)
    this.setStatus("Sending code…")

    try {
      const firebase = await loadFirebase()
      this.firebase = firebase

      if (!this.app || !this.auth) {
        this.app = firebase.initializeApp(this.config, `vroom-rider-${Date.now()}`)
        this.auth = firebase.getAuth(this.app)
      }

      const phone = normalizePhone(this.phoneInput.value)
      this.phoneLabel.textContent = phone

      if (!this.recaptcha) {
        const container = this.el.querySelector("[data-recaptcha-container]")
        this.recaptcha = new firebase.RecaptchaVerifier(this.auth, container, {
          size: "invisible",
        })
      }

      this.confirmation = await firebase.signInWithPhoneNumber(this.auth, phone, this.recaptcha)
      this.phoneStep.classList.add("hidden")
      this.otpStep.classList.remove("hidden")
      this.codeInput.focus()
      this.setStatus("")
      this.setBusy(false)
    } catch (error) {
      if (this.isCaptchaError(error) && !this.visibleCaptchaTried) {
        this.visibleCaptchaTried = true
        this.setError("Complete the verification below, then try again.")
        this.setStatus("")
        this.setBusy(false)
        this.showVisibleRecaptcha()
        return
      }

      this.setError(this.messageFor(error))
      console.error("[Vroom Firebase]", error)
      this.setStatus("")
      this.setBusy(false)
      this.resetRecaptcha()
    }
  },

  isCaptchaError(error) {
    const code = error?.code || ""
    return /invalid-app-credential|app-credential|captcha/.test(code)
  },

  showVisibleRecaptcha() {
    const host = this.el.querySelector("[data-recaptcha-container]")
    if (!host) return
    host.classList.remove("hidden")
    this.resetRecaptcha()

    // The invisible verifier already rendered in the original container.
    // Give the visible fallback a fresh element so Firebase does not complain
    // that reCAPTCHA was already rendered in this element.
    const container = document.createElement("div")
    container.id = `recaptcha-visible-${Date.now()}`
    host.replaceChildren(container)

    this.recaptcha = new this.firebase.RecaptchaVerifier(this.auth, container, {size: "normal"})
    this.recaptcha.render().catch(() => {})
  },

  async verifyCode() {
    if (!this.confirmation) {
      this.setError("Request a fresh code first.")
      return
    }

    if (this.verifying) return
    this.verifying = true
    this.setError("")
    this.setBusy(true)
    this.setStatus("Verifying your number…")

    try {
      const result = await this.confirmation.confirm(this.codeInput.value)
      const idToken = await result.user.getIdToken(true)
      this.setStatus("Signed in. Loading your stages…")
      this.pushEvent("firebase_login", { id_token: idToken })
    } catch (error) {
      this.verifying = false
      this.setError(this.messageFor(error))
      console.error("[Vroom Firebase]", error)
      this.setStatus("")
      this.setBusy(false)
    }
  },

  showPhone() {
    this.otpStep.classList.add("hidden")
    this.phoneStep.classList.remove("hidden")
    this.setError("")
    this.setStatus("")
    this.codeInput.value = ""
    this.verifying = false
    this.phoneInput.focus()
    this.resetRecaptcha()
  },

  setBusy(busy) {
    this.el.querySelectorAll("button").forEach((button) => {
      button.disabled = busy
    })
    if (!busy) this.updateSendButton()
  },

  setStatus(message) {
    if (this.statusEl) this.statusEl.textContent = message
  },

  setError(message) {
    this.errorEls.forEach((element) => {
      element.textContent = message
      element.classList.toggle("hidden", !message)
    })
  },

  resetRecaptcha() {
    if (this.recaptcha) {
      this.recaptcha.clear()
      this.recaptcha = null
    }
  },

  messageFor(error) {
    const code = error?.code || ""
    if (code.includes("invalid-phone-number")) return "Enter a valid Kenyan phone number."
    if (code.includes("too-many-requests")) return "Too many attempts. Try again later."
    if (code.includes("invalid-verification-code")) return "That code is not right. Try again."
    if (code.includes("code-expired")) return "That code expired. Request a new one."
    if (code.includes("unauthorized-domain"))
      return "This domain is not authorised for Firebase sign-in. Use SMS instead."
    if (code.includes("operation-not-allowed"))
      return "Firebase phone sign-in is not enabled for this project. Use SMS instead."
    if (code.includes("billing-not-enabled") || code.includes("quota-exceeded"))
      return "Firebase SMS is unavailable right now. Use SMS instead."
    if (code.includes("invalid-app-credential") || code.includes("captcha") || code.includes("app-credential"))
      return "Firebase could not verify this browser. Try again, or use SMS instead."
    if (code.includes("network"))
      return "Network problem. Check your connection and retry."
    const detail = [code, error?.message].filter(Boolean).join(" — ")
    return `Could not complete sign in${detail ? ` (${detail})` : ""}. Try again.`
  },

  destroyed() {
    this.el.querySelector("[data-firebase-send]")?.removeEventListener("click", this.onSend)
    this.el.querySelector("[data-firebase-verify]")?.removeEventListener("click", this.onVerify)
    this.codeInput?.removeEventListener("input", this.onCodeInput)
    this.el
      .querySelector("[data-firebase-change-phone]")
      ?.removeEventListener("click", this.onChangePhone)
    this.el.querySelector("[data-firebase-sms]")?.removeEventListener("click", this.onSms)
    this.agreeInput?.removeEventListener("change", this.onAgree)
    this.resetRecaptcha()

    loadFirebase()
      .then((firebase) => {
        if (this.auth) firebase.signOut(this.auth).catch(() => {})
        if (this.app) firebase.deleteApp(this.app).catch(() => {})
      })
      .catch(() => {})
  },
}

export default FirebaseLogin
