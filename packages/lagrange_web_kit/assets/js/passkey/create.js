// Plays the browser half of a passkey registration over the socket (design
// D9): answers `<prefix>:create` with `<prefix>:created` or `<prefix>:failed`.
// A browser that cannot create passkeys, or with `platform` one without a
// user-verifying platform authenticator, says so with `<prefix>:unsupported`;
// `mounted` resolves to whether it can create one.
import { credentialToJSON, parseCreationOptions } from "./json.js"

export const canCreate = (env = globalThis) =>
  typeof env.PublicKeyCredential === "function" && typeof env.navigator?.credentials?.create === "function"

const hasPlatform = async (env) => {
  try {
    return (await env.PublicKeyCredential.isUserVerifyingPlatformAuthenticatorAvailable?.()) === true
  } catch {
    return false
  }
}

export function createHook(env = globalThis, { prefix = "passkey", platform = false } = {}) {
  return {
    async mounted() {
      this.handleEvent(`${prefix}:create`, async ({ challengeId, publicKey }) => {
        try {
          const options = parseCreationOptions(publicKey, env)
          const credential = await env.navigator.credentials.create({ publicKey: options })
          this.pushEvent(`${prefix}:created`, { challengeId, credential: credentialToJSON(credential) })
        } catch (error) {
          this.pushEvent(`${prefix}:failed`, { name: error?.name || "Error" })
        }
      })

      if (!canCreate(env) || (platform && !(await hasPlatform(env)))) {
        this.pushEvent(`${prefix}:unsupported`, {})
        return false
      }
      return true
    },
  }
}

export default createHook()
