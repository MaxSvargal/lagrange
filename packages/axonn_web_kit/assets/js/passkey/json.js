// WebAuthn Level 3 JSON <-> browser objects. Uses the browser's own
// parse*FromJSON and toJSON() where present; otherwise base64url only.

const toBytes = (text) => {
  const base64 = text.replace(/-/g, "+").replace(/_/g, "/")
  const padded = base64 + "=".repeat((4 - (base64.length % 4)) % 4)
  return Uint8Array.from(atob(padded), (c) => c.charCodeAt(0))
}

const toText = (buffer) => {
  if (buffer == null) return undefined
  const bytes = buffer instanceof Uint8Array ? buffer : new Uint8Array(buffer)
  let binary = ""
  for (const byte of bytes) binary += String.fromCharCode(byte)
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "")
}

const descriptors = (list) =>
  (list || []).map((descriptor) => ({ ...descriptor, id: toBytes(descriptor.id) }))

export function parseRequestOptions(json, env = globalThis) {
  const parse = env.PublicKeyCredential?.parseRequestOptionsFromJSON
  if (parse) return parse.call(env.PublicKeyCredential, json)

  return {
    ...json,
    challenge: toBytes(json.challenge),
    allowCredentials: descriptors(json.allowCredentials),
  }
}

export function parseCreationOptions(json, env = globalThis) {
  const parse = env.PublicKeyCredential?.parseCreationOptionsFromJSON
  if (parse) return parse.call(env.PublicKeyCredential, json)

  return {
    ...json,
    challenge: toBytes(json.challenge),
    user: { ...json.user, id: toBytes(json.user.id) },
    excludeCredentials: descriptors(json.excludeCredentials),
  }
}

export function credentialToJSON(credential) {
  if (typeof credential.toJSON === "function") return credential.toJSON()

  const response = credential.response
  const json = {
    clientDataJSON: toText(response.clientDataJSON),
  }

  if (response.attestationObject) {
    json.attestationObject = toText(response.attestationObject)
    json.transports = response.getTransports?.() || []
  } else {
    json.authenticatorData = toText(response.authenticatorData)
    json.signature = toText(response.signature)
    const handle = toText(response.userHandle)
    if (handle) json.userHandle = handle
  }

  return {
    id: credential.id,
    rawId: toText(credential.rawId),
    type: credential.type,
    authenticatorAttachment: credential.authenticatorAttachment ?? null,
    clientExtensionResults: credential.getClientExtensionResults?.() || {},
    response: json,
  }
}

export { toBytes, toText }
