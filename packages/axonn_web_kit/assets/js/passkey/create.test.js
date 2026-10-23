import { test } from "node:test"
import assert from "node:assert/strict"
import { createHook } from "./create.js"

const settle = () => new Promise((resolve) => setImmediate(resolve))

function mount(env, opts) {
  const pushed = []
  const handlers = {}
  const hook = Object.assign(createHook(env, opts), {
    pushEvent: (event, payload) => pushed.push([event, payload]),
    handleEvent: (event, fn) => (handlers[event] = fn),
  })
  hook.mounted()
  return { pushed, handlers }
}

const publicKey = { challenge: "AAEC", user: { id: "AQ", name: "a@example.test" }, excludeCredentials: [] }

test("a browser without WebAuthn says adding is unavailable", async () => {
  const { pushed } = mount({ navigator: {} })
  await settle()
  assert.deepEqual(pushed, [["passkey:unsupported", {}]])
})

test("with `platform`, no user-verifying platform authenticator withdraws the offer", async () => {
  const PublicKeyCredential = Object.assign(function () {}, {
    isUserVerifyingPlatformAuthenticatorAvailable: async () => false,
  })
  const env = { PublicKeyCredential, navigator: { credentials: { create: async () => ({}) } } }
  const { pushed } = mount(env, { prefix: "passkey_offer", platform: true })
  await settle()
  assert.deepEqual(pushed, [["passkey_offer:unsupported", {}]])

  PublicKeyCredential.isUserVerifyingPlatformAuthenticatorAvailable = async () => true
  const available = mount(env, { prefix: "passkey_offer", platform: true })
  await settle()
  assert.deepEqual(available.pushed, [])
})

test("a created credential goes back as JSON with its challenge id", async () => {
  const credential = { toJSON: () => ({ id: "cred" }) }
  let options
  const env = {
    PublicKeyCredential: function () {},
    navigator: { credentials: { create: async (arg) => ((options = arg), credential) } },
  }
  const { pushed, handlers } = mount(env)
  handlers["passkey:create"]({ challengeId: "c1", publicKey })
  await settle()

  assert.deepEqual(Array.from(options.publicKey.challenge), [0, 1, 2])
  assert.deepEqual(pushed, [["passkey:created", { challengeId: "c1", credential: { id: "cred" } }]])
})

test("a cancelled prompt reports the error's name", async () => {
  const cancelled = Object.assign(new Error("cancelled"), { name: "NotAllowedError" })
  const env = {
    PublicKeyCredential: function () {},
    navigator: { credentials: { create: async () => Promise.reject(cancelled) } },
  }
  const { pushed, handlers } = mount(env)
  handlers["passkey:create"]({ challengeId: "c1", publicKey })
  await settle()

  assert.deepEqual(pushed, [["passkey:failed", { name: "NotAllowedError" }]])
})
