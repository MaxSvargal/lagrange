// The post-sign-in passkey offer: the create
// ceremony under `passkey_offer:*`, withdrawn without a platform authenticator.
// In native mode it asks for the ceremony at once, so the browser's prompt is
// the whole offer.
import { createHook } from "./create.js"

const base = createHook(globalThis, { prefix: "passkey_offer", platform: true })

export default {
  async mounted() {
    const supported = await base.mounted.call(this)
    if (supported && this.el.dataset.mode === "native") this.pushEvent("passkey_offer_add", {})
  },
}
