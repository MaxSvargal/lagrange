import { test } from "node:test"
import assert from "node:assert/strict"
import { RENEW_MS, startConditional } from "./conditional.js"

const tick = () => new Promise((resolve) => setImmediate(resolve))
const settle = async () => {
  for (let i = 0; i < 10; i++) await tick()
}

function fakeClock() {
  let now = 0
  let next = 1
  const pending = new Map()

  return {
    set(fn, ms) {
      const id = next++
      pending.set(id, { at: now + ms, fn })
      return id
    },
    clear(id) {
      pending.delete(id)
    },
    async advance(ms) {
      const until = now + ms
      for (;;) {
        const due = [...pending.entries()].filter(([, t]) => t.at <= until).sort((a, b) => a[1].at - b[1].at)[0]
        if (!due) break
        const [id, timer] = due
        pending.delete(id)
        now = timer.at
        timer.fn()
        await settle()
      }
      now = until
    },
  }
}

function fakeEnv({ available = true, get } = {}) {
  const requests = []
  const posts = []
  let issued = 0

  const env = {
    requests,
    posts,
    PublicKeyCredential:
      available === "missing"
        ? {}
        : { isConditionalMediationAvailable: async () => available },
    navigator: {
      credentials: {
        get(options) {
          const request = { options, aborted: false }
          requests.push(request)
          return new Promise((resolve, reject) => {
            options.signal.addEventListener("abort", () => {
              request.aborted = true
              reject(Object.assign(new Error("aborted"), { name: "AbortError" }))
            })
            request.resolve = resolve
            request.reject = reject
            get?.(request)
          })
        },
      },
    },
    async fetch(url, init = {}) {
      if (init.method === "POST") {
        posts.push({ url, init, body: JSON.parse(init.body) })
        return { ok: true, status: 200, json: async () => ({ redirect: "/workspace/studio" }) }
      }
      issued += 1
      return {
        ok: true,
        status: 200,
        json: async () => ({
          challengeId: `challenge-${issued}`,
          publicKey: { challenge: "AAAA", rpId: "localhost", allowCredentials: [] },
        }),
      }
    },
  }

  return env
}

function fakeForm() {
  const listeners = new Map()
  return {
    addEventListener: (name, fn) => listeners.set(name, fn),
    removeEventListener: (name) => listeners.delete(name),
    submit: () => listeners.get("submit")?.(),
  }
}

const start = (env, extra = {}) =>
  startConditional({
    optionsUrl: "/auth/user/passkey/options",
    signInUrl: "/auth/user/passkey/sign_in",
    csrfToken: "csrf",
    env,
    ...extra,
  })

test("asks for a conditional credential with fresh options", async () => {
  const env = fakeEnv()
  const clock = fakeClock()
  start(env, { timers: clock })
  await settle()

  assert.equal(env.requests.length, 1)
  assert.equal(env.requests[0].options.mediation, "conditional")
})

test("submitting the password form aborts the pending request and starts no other", async () => {
  const env = fakeEnv()
  const clock = fakeClock()
  const form = fakeForm()
  start(env, { timers: clock, form })
  await settle()

  form.submit()
  await settle()
  assert.equal(env.requests[0].aborted, true)

  await clock.advance(RENEW_MS * 3)
  assert.equal(env.requests.length, 1)
})

test("renews the request at 4 minutes, before the challenge expires", async () => {
  const env = fakeEnv()
  const clock = fakeClock()
  start(env, { timers: clock })
  await settle()

  await clock.advance(RENEW_MS - 1)
  assert.equal(env.requests.length, 1)
  assert.equal(env.requests[0].aborted, false)

  await clock.advance(1)
  assert.equal(env.requests[0].aborted, true)
  assert.equal(env.requests.length, 2)
  assert.equal(env.requests.filter((r) => !r.aborted).length, 1)
})

test("a dismissed prompt restarts silently", async () => {
  const env = fakeEnv()
  const clock = fakeClock()
  const refusals = []
  start(env, { timers: clock, onRefused: (e) => refusals.push(e) })
  await settle()

  env.requests[0].reject(Object.assign(new Error("dismissed"), { name: "NotAllowedError" }))
  await settle()
  await clock.advance(1000)

  assert.equal(env.requests.length, 2)
  assert.deepEqual(refusals, [])
})

test("posts the credential with the challenge id and follows the redirect", async () => {
  const env = fakeEnv()
  const clock = fakeClock()
  const admitted = []
  start(env, { timers: clock, onAdmitted: (to) => admitted.push(to) })
  await settle()

  env.requests[0].resolve({ toJSON: () => ({ id: "cred", response: {} }) })
  await settle()

  assert.equal(env.posts.length, 1)
  assert.equal(env.posts[0].init.headers["x-csrf-token"], "csrf")
  assert.deepEqual(env.posts[0].body, { challengeId: "challenge-1", credential: { id: "cred", response: {} } })
  assert.deepEqual(admitted, ["/workspace/studio"])
})

for (const available of ["missing", false]) {
  test(`stops, leaving the form as is, when conditional mediation is ${available === "missing" ? "missing" : "false"}`, async () => {
    const env = fakeEnv({ available })
    const clock = fakeClock()
    const { started } = start(env, { timers: clock })

    assert.equal(await started, false)
    await clock.advance(RENEW_MS * 2)
    assert.equal(env.requests.length, 0)
  })
}
