import { test } from "node:test"
import assert from "node:assert/strict"
import { createOutbox } from "./outbox.js"

function deferred() {
  let resolve
  const promise = new Promise((r) => { resolve = r })
  return { promise, resolve }
}

test("web-shell/FR-1959/S1 queued presses replay in order, each after the previous reply", async () => {
  const outbox = createOutbox()
  const group = {}
  const sent = []
  const answered = []
  const first = deferred()

  outbox.add({ group, token: 1, send: () => { sent.push("A"); return first.promise }, done: (reply) => answered.push(["A", reply]) })
  outbox.add({ group, token: 2, send: () => { sent.push("B"); return Promise.resolve({ ok: true }) }, done: (reply) => answered.push(["B", reply]) })

  const replay = outbox.replay()
  assert.equal(outbox.replay(), replay)
  await Promise.resolve()
  assert.deepEqual(sent, ["A"])
  assert.ok(outbox.holds(group, 2))

  first.resolve({ ok: true })
  await replay

  assert.deepEqual(sent, ["A", "B"])
  assert.deepEqual(answered, [["A", { ok: true }], ["B", { ok: true }]])
  assert.equal(outbox.size(), 0)
})

test("web-shell/FR-1959/S2 a refused or failed replay is answered and the next one still goes", async () => {
  const outbox = createOutbox()
  const group = {}
  const answered = []

  outbox.add({ group, token: 1, send: async () => ({ ok: false, reason: "No right to change fields" }), done: (reply) => answered.push(reply) })
  outbox.add({ group, token: 2, send: async () => { throw new Error("the pressed element left") }, done: (reply) => answered.push(reply) })
  outbox.add({ group, token: 3, send: async () => ({ ok: true }), done: (reply) => answered.push(reply) })

  await outbox.replay()

  assert.deepEqual(answered, [{ ok: false, reason: "No right to change fields" }, null, { ok: true }])
})

test("web-shell/FR-1959/S1 a token is held per group", () => {
  const outbox = createOutbox()
  const one = {}
  outbox.add({ group: one, token: 1, send: async () => ({ ok: true }), done: () => {} })

  assert.ok(outbox.holds(one, 1))
  assert.equal(outbox.holds({}, 1), false)
})
