// The post-sign-in passkey offer (`studio/FR-359`, design D12): the create
// ceremony under `passkey_offer:*`, withdrawn without a platform authenticator.
import { createHook } from "./create.js"

export default createHook(globalThis, { prefix: "passkey_offer", platform: true })
