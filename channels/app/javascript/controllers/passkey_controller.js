import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["username", "button", "error", "inviteCode"]
  static values = { optionsUrl: String, verifyUrl: String, reset: Boolean }

  async login() {
    await this.run(false)
  }

  async register(event) {
    event.preventDefault()
    await this.run(true)
  }

  async run(registration) {
    this.errorTarget.hidden = true
    this.buttonTarget.disabled = true
    try {
      if (!window.PublicKeyCredential || !PublicKeyCredential.parseCreationOptionsFromJSON || !PublicKeyCredential.parseRequestOptionsFromJSON) {
        throw new Error("This browser does not support passkeys. Use a current browser over HTTPS.")
      }
      const token = window.location.hash.slice(1)
      const code = registration ? this.inviteCodeTarget.value.trim() : null
      if (registration && !token && !/^[0-9]{4}$/.test(code)) throw new Error("Enter the four-digit invitation code.")
      const username = this.hasUsernameTarget ? this.usernameTarget.value.trim() : ""
      const options = await this.post(this.optionsUrlValue, registration ? { invite_token: token, invite_code: code, username } : (this.resetValue ? {} : { username }))
      const publicKey = registration
        ? PublicKeyCredential.parseCreationOptionsFromJSON(options)
        : PublicKeyCredential.parseRequestOptionsFromJSON(options)
      const credential = registration
        ? await navigator.credentials.create({ publicKey })
        : await navigator.credentials.get({ publicKey })
      if (!credential) throw new Error("No passkey was returned. Please try again.")
      const result = await this.post(this.verifyUrlValue, { credential: credential.toJSON() })
      window.location.assign(result.redirect)
    } catch (error) {
      this.errorTarget.textContent = error.name === "NotAllowedError"
        ? "Passkey request cancelled or no matching passkey was available. Check the selected account and Chrome profile, and allow Chrome access to Apple Passwords."
        : error.message || "Passkey operation failed. Please try again."
      this.errorTarget.hidden = false
      this.buttonTarget.disabled = false
    }
  }

  async post(url, body) {
    const response = await fetch(url, {
      method: "POST",
      credentials: "same-origin",
      headers: { "Content-Type": "application/json", "X-CSRF-Token": document.querySelector('meta[name="csrf-token"]').content },
      body: JSON.stringify(body)
    })
    if (!response.headers.get("content-type")?.includes("application/json")) {
      throw new Error("The request failed. Reload the page and try again.")
    }
    const data = await response.json()
    if (!response.ok) throw new Error(data.error || "The request failed. Please try again.")
    return data
  }
}
