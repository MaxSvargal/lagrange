// The post-sign-in passkey offer: the create
// ceremony under `passkey_offer:*`, withdrawn without a platform authenticator.
import { createHook } from "./create.js"

export default createHook(globalThis, { prefix: "passkey_offer", platform: true })
