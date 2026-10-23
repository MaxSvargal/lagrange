// Conditional-mediation passkey sign-in (design D5): one pending request at a
// time, renewed before its challenge expires, aborted when the form submits,
// and held while the page is hidden.

import { credentialToJSON, parseRequestOptions } from "./json.js"

export const RENEW_MS = 4 * 60 * 1000
export const RETRY_MS = 1000

const SILENT = new Set(["NotAllowedError", "AbortError"])

export async function conditionalAvailable(env = globalThis) {
  try {
    return (await env.PublicKeyCredential?.isConditionalMediationAvailable?.()) === true
  } catch {
    return false
  }
}

export function startConditional({
  optionsUrl,
  signInUrl,
  csrfToken,
  form,
  onRefused = () => {},
  onAdmitted = (redirect) => env.location.assign(redirect),
  env = globalThis,
  timers = { set: (fn, ms) => setTimeout(fn, ms), clear: (id) => clearTimeout(id) },
}) {
  let stopped = false
  let controller = null
  let renewal = null
  let retry = null

  const abort = () => {
    timers.clear(renewal)
    timers.clear(retry)
    renewal = retry = null
    controller?.abort()
    controller = null
  }

  const hidden = () => env.document?.hidden === true

  const onVisibility = () => (hidden() ? abort() : controller || run())

  const stop = () => {
    stopped = true
    abort()
    form?.removeEventListener("submit", stop)
    env.document?.removeEventListener?.("visibilitychange", onVisibility)
  }

  const later = (ms) => {
    if (stopped) return
    timers.clear(retry)
    retry = timers.set(run, ms)
  }

  const renew = () => {
    abort()
    run()
  }

  async function run() {
    if (stopped) return
    abort()
    if (hidden()) return
    const own = new AbortController()
    controller = own
    renewal = timers.set(renew, RENEW_MS)

    let options
    try {
      const reply = await env.fetch(optionsUrl, {
        credentials: "same-origin",
        signal: own.signal,
      })
      if (!reply.ok) return reply.status >= 500 ? later(RENEW_MS) : stop()
      options = await reply.json()
    } catch (error) {
      if (own.signal.aborted) return
      return later(RETRY_MS)
    }

    let credential
    try {
      credential = await env.navigator.credentials.get({
        mediation: "conditional",
        publicKey: parseRequestOptions(options.publicKey, env),
        signal: own.signal,
      })
    } catch (error) {
      if (own.signal.aborted) return
      if (SILENT.has(error?.name)) return later(RETRY_MS)
      return stop()
    }

    if (stopped || own !== controller || !credential) return
    abort()

    try {
      const reply = await env.fetch(signInUrl, {
        method: "POST",
        credentials: "same-origin",
        headers: {
          "content-type": "application/json",
          "x-csrf-token": csrfToken,
        },
        body: JSON.stringify({ challengeId: options.challengeId, credential: credentialToJSON(credential) }),
      })
      const body = await reply.json().catch(() => ({}))

      if (reply.ok && typeof body.redirect === "string") {
        stop()
        onAdmitted(body.redirect)
      } else {
        onRefused(body.error)
        later(RETRY_MS)
      }
    } catch {
      onRefused()
      later(RETRY_MS)
    }
  }

  form?.addEventListener("submit", stop)
  env.document?.addEventListener?.("visibilitychange", onVisibility)

  const started = conditionalAvailable(env).then((available) => {
    if (available && !stopped) run()
    else stop()
    return available
  })

  return { stop, started }
}
