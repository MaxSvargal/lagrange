// Starts conditional passkey sign-in on a form carrying `data-passkey-options`
// (the options URL) and `data-passkey-sign-in` (the strategy's sign-in URL).
import { startConditional } from "./conditional.js"

export default {
  mounted() {
    if (!this.el.dataset.passkeyOptions) return

    const refusal = this.el.querySelector('[data-part="identity-refusal"]')

    this.conditional = startConditional({
      optionsUrl: this.el.dataset.passkeyOptions,
      signInUrl: this.el.dataset.passkeySignIn,
      csrfToken: document.querySelector("meta[name='csrf-token']")?.content,
      form: this.el,
      onRefused: (message) => {
        if (refusal && message) refusal.textContent = message
      },
      onAdmitted: (redirect) => window.location.assign(redirect),
    })
  },
  destroyed() {
    this.conditional?.stop()
  },
}
