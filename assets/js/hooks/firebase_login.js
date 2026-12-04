// Firebase phone sign-in for the production rider login.
//
// The Firebase Web SDK verifies the phone number with Google and returns an ID
// token. The token is sent to the LiveView, which verifies it server-side before
// creating a session; this hook never decides which account is trusted.

import { initializeApp, deleteApp } from "firebase/app"
import {
  RecaptchaVerifier,
  getAuth,
  signInWithPhoneNumber,
  signOut,
} from "firebase/auth"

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
    const config = JSON.parse(this.el.dataset.firebaseConfig)
    this.app = initializeApp(config, `vroom-rider-${Date.now()}`)
    this.auth = getAuth(this.app)
    this.recaptcha = null
    this.confirmation = null

    this.phoneStep = this.el.querySelector("[data-firebase-step='phone']")
    this.otpStep = this.el.querySelector("[data-firebase-step='otp']")
    this.phoneInput = this.el.querySelector("[data-firebase-phone]")
    this.codeInput = this.el.querySelector("[data-firebase-code]")
    this.phoneLabel = this.el.querySelector("[data-firebase-phone-label]")
    this.errorEls = [...this.el.querySelectorAll("[data-firebase-error]")]
    this.statusEl = this.el.querySelector("[data-firebase-status]")

    this.onSend = () => this.sendCode()
    this.onVerify = () => this.verifyCode()
    this.onChangePhone = () => this.showPhone()

    this.el.querySelector("[data-firebase-send]")?.addEventListener("click", this.onSend)
    this.el.querySelector("[data-firebase-verify]")?.addEventListener("click", this.onVerify)
    this.el
      .querySelector("[data-firebase-change-phone]")
      ?.addEventListener("click", this.onChangePhone)

    this.handleEvent("firebase_error", ({ message }) => {
      this.setError(message || "Sign in failed. Try again.")
      this.setBusy(false)
    })
  },

  async sendCode() {
    this.setError("")
    this.setBusy(true)
    this.setStatus("Sending code…")

    try {
      const phone = normalizePhone(this.phoneInput.value)
      this.phoneLabel.textContent = phone

      if (!this.recaptcha) {
        const container = this.el.querySelector("[data-recaptcha-container]")
        this.recaptcha = new RecaptchaVerifier(this.auth, container, { size: "invisible" })
      }

      this.confirmation = await signInWithPhoneNumber(this.auth, phone, this.recaptcha)
      this.phoneStep.classList.add("hidden")
      this.otpStep.classList.remove("hidden")
      this.codeInput.focus()
      this.setStatus("")
      this.setBusy(false)
    } catch (error) {
      this.setError(this.messageFor(error))
      this.setStatus("")
      this.setBusy(false)
      this.resetRecaptcha()
    }
  },

  async verifyCode() {
    if (!this.confirmation) {
      this.setError("Request a fresh code first.")
      return
    }

    this.setError("")
    this.setBusy(true)
    this.setStatus("Verifying your number…")

    try {
      const result = await this.confirmation.confirm(this.codeInput.value)
      const idToken = await result.user.getIdToken(true)
      this.setStatus("Signed in. Loading your stages…")
      this.pushEvent("firebase_login", { id_token: idToken })
    } catch (error) {
      this.setError(this.messageFor(error))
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
    this.phoneInput.focus()
    this.resetRecaptcha()
  },

  setBusy(busy) {
    this.el.querySelectorAll("button").forEach((button) => {
      button.disabled = busy
    })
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
    if (code.includes("captcha")) return "Could not verify reCAPTCHA. Refresh and try again."
    if (code.includes("network")) return "Network problem. Check your connection and retry."
    return "Could not complete sign in. Try again."
  },

  destroyed() {
    this.el.querySelector("[data-firebase-send]")?.removeEventListener("click", this.onSend)
    this.el.querySelector("[data-firebase-verify]")?.removeEventListener("click", this.onVerify)
    this.el
      .querySelector("[data-firebase-change-phone]")
      ?.removeEventListener("click", this.onChangePhone)
    this.resetRecaptcha()
    signOut(this.auth).catch(() => {})
    deleteApp(this.app).catch(() => {})
  },
}

export default FirebaseLogin
