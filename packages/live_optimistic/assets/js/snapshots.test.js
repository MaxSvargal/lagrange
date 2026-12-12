import { test } from "node:test"
import assert from "node:assert/strict"
import { LIMIT, openSnapshots } from "./snapshots.js"

function memory() {
  const rows = new Map()
  const state = { stamp: null, rows }
  return {
    state,
    stamp: async () => state.stamp,
    setStamp: async (stamp) => { state.stamp = stamp },
    entries: async () => [...rows],
    put: async (key, value) => { rows.set(key, value) },
    delete: async (key) => { rows.delete(key) },
    clear: async () => {
      state.stamp = null
      rows.clear()
    }
  }
}

const snap = (records = [], at = 1) => ({ html: "<div>x</div>", records, at })

test("web-shell/FR-1956/S1 a stored location is read back under its scope and build", async () => {
  const backend = memory()
  const first = await openSnapshots(backend, { scope: "u1:t1", build: "v1" })
  await first.put("/b", snap(["tenant:t1:row:7"]))

  const again = await openSnapshots(backend, { scope: "u1:t1", build: "v1" })
  assert.deepEqual(again.get("/b").records, ["tenant:t1:row:7"])
  assert.ok([...backend.state.rows.keys()].every((key) => key.startsWith("u1:t1|v1|")))
})

test("web-shell/FR-1956/S2 the least recently visited location leaves past the limit", async () => {
  const snapshots = await openSnapshots(memory(), { scope: "u1:t1", build: "v1" })
  for (let at = 0; at <= LIMIT; at++) { await snapshots.put(`/p${at}`, snap([], at)) }

  assert.equal(snapshots.get("/p0"), undefined)
  for (let at = 1; at <= LIMIT; at++) { assert.ok(snapshots.get(`/p${at}`), `/p${at} stays`) }
})

test("web-shell/FR-1957/S1 a changed record drops the snapshots naming it", async () => {
  const backend = memory()
  const snapshots = await openSnapshots(backend, { scope: "u1:t1", build: "v1" })
  await snapshots.put("/rows", snap(["tenant:t1:row:7"]))
  await snapshots.put("/other", snap(["tenant:t1:row:8"]))

  await snapshots.invalidate({ records: ["tenant:t1:row:7"] })

  assert.equal(snapshots.get("/rows"), undefined)
  assert.ok(snapshots.get("/other"))
  assert.deepEqual([...backend.state.rows.keys()], ["u1:t1|v1|/other"])

  await snapshots.invalidate({ all: true })
  assert.equal(backend.state.rows.size, 0)
})

test("web-shell/FR-1957/S2 a new build drops every snapshot", async () => {
  const backend = memory()
  await (await openSnapshots(backend, { scope: "u1:t1", build: "v1" })).put("/b", snap())

  const next = await openSnapshots(backend, { scope: "u1:t1", build: "v2" })

  assert.equal(next.get("/b"), undefined)
  assert.equal(backend.state.rows.size, 0)
})

test("web-shell/FR-1960/S1 another tenant reads nothing of the first", async () => {
  const backend = memory()
  await (await openSnapshots(backend, { scope: "u1:t1", build: "v1" })).put("/b", snap())

  const other = await openSnapshots(backend, { scope: "u1:t2", build: "v1" })

  assert.equal(other.get("/b"), undefined)
  assert.equal(backend.state.rows.size, 0)
})

test("web-shell/FR-1960/S1 a row of another scope left in storage is never read", async () => {
  const backend = memory()
  backend.state.stamp = "u1:t1|v1"
  backend.state.rows.set("u1:t2|v1|/b", snap())

  const snapshots = await openSnapshots(backend, { scope: "u1:t1", build: "v1" })

  assert.equal(snapshots.get("/b"), undefined)
  assert.equal(snapshots.get("u1:t2|v1|/b"), undefined)
})

test("web-shell/FR-1960/S1 a tab still on the old scope stores nothing", async () => {
  const backend = memory()
  const stale = await openSnapshots(backend, { scope: "u1:t1", build: "v1" })
  await openSnapshots(backend, { scope: "u1:t2", build: "v1" })

  await stale.put("/b", snap())

  assert.equal(backend.state.rows.size, 0)
})

test("web-shell/FR-1960/S2 forgetting and an empty scope store nothing", async () => {
  const backend = memory()
  const snapshots = await openSnapshots(backend, { scope: "u1:t1", build: "v1" })
  await snapshots.put("/b", snap())

  await snapshots.forget()
  await snapshots.put("/c", snap())
  assert.equal(snapshots.get("/b"), undefined)
  assert.equal(backend.state.rows.size, 0)

  const signedOut = await openSnapshots(backend, { scope: "", build: "v1" })
  await signedOut.put("/d", snap())
  assert.equal(backend.state.rows.size, 0)
  assert.equal(backend.state.stamp, null)
})
