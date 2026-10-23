import { test } from "node:test"
import assert from "node:assert/strict"
import { credentialToJSON, parseRequestOptions, toBytes, toText } from "./json.js"

test("base64url round-trips bytes without padding", () => {
  const bytes = Uint8Array.from([251, 255, 0, 1, 2])
  assert.equal(toText(bytes), "-_8AAQI")
  assert.deepEqual(toBytes("-_8AAQI"), bytes)
})

test("request options decode the challenge and allowed ids when the browser cannot", () => {
  const options = parseRequestOptions(
    { challenge: "AAE", rpId: "localhost", allowCredentials: [{ type: "public-key", id: "Ag" }] },
    {},
  )
  assert.deepEqual(options.challenge, Uint8Array.from([0, 1]))
  assert.deepEqual(options.allowCredentials[0].id, Uint8Array.from([2]))
  assert.equal(options.rpId, "localhost")
})

test("an assertion without toJSON() is encoded as Level 3 JSON", () => {
  const json = credentialToJSON({
    id: "AQ",
    rawId: Uint8Array.from([1]).buffer,
    type: "public-key",
    response: {
      clientDataJSON: Uint8Array.from([2]).buffer,
      authenticatorData: Uint8Array.from([3]).buffer,
      signature: Uint8Array.from([4]).buffer,
      userHandle: Uint8Array.from([5]).buffer,
    },
  })

  assert.deepEqual(json, {
    id: "AQ",
    rawId: "AQ",
    type: "public-key",
    authenticatorAttachment: null,
    clientExtensionResults: {},
    response: { clientDataJSON: "Ag", authenticatorData: "Aw", signature: "BA", userHandle: "BQ" },
  })
})
