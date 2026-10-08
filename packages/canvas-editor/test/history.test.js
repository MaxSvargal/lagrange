import { test } from "node:test"
import assert from "node:assert/strict"
import { createHistory } from "../src/history.js"
import { random } from "./tree.js"

const model = () => {
  let past = []
  let future = []
  return {
    act(kind, id) {
      if (kind === "do") { past.push(id); future = [] }
      if (kind === "undo" && past.length) { future.push(past.pop()) }
      if (kind === "redo" && future.length) { past.push(future.pop()) }
    },
    past: () => past.slice(),
    future: () => future.slice()
  }
}

test("any interleaving of do, undo and redo matches the reference model", () => {
  for (let seed = 1; seed <= 1000; seed++) {
    const rand = random(seed)
    const history = createHistory()
    const reference = model()
    let id = 0
    for (let step = 0; step < 40; step++) {
      const kind = rand.pick(["do", "do", "undo", "redo"])
      if (kind === "do") { id += 1; history.record({ op: id }) }
      if (kind === "undo") { history.undo() }
      if (kind === "redo") { history.redo() }
      reference.act(kind, id)
    }
    assert.deepEqual(history.past().map((e) => e.op), reference.past(), `seed ${seed}`)
    assert.deepEqual(history.future().map((e) => e.op), reference.future(), `seed ${seed}`)
  }
})

test("rebuilding from the recorded rows gives the stacks the session had", () => {
  for (let seed = 1; seed <= 1000; seed++) {
    const rand = random(seed)
    const live = createHistory()
    const rows = []
    let seq = 0
    for (let step = 0; step < 30; step++) {
      const kind = rand.pick(["do", "do", "undo", "redo"])
      if (kind === "do") {
        seq += 1
        rows.push({ seq, op: seq })
        live.record({ op: seq, head: seq })
      } else {
        const entry = kind === "undo" ? live.undo() : live.redo()
        if (entry) {
          seq += 1
          rows.push({ seq, reverses: entry.head, op: null })
          entry.head = seq
        }
      }
    }
    const rebuilt = createHistory().rebuild(rand() < 0.5 ? rows : rows.slice().reverse())
    assert.deepEqual(rebuilt.past().map((e) => e.op), live.past().map((e) => e.op), `seed ${seed}`)
    assert.deepEqual(rebuilt.future().map((e) => e.op), live.future().map((e) => e.op), `seed ${seed}`)
    assert.deepEqual(rebuilt.past().map((e) => e.head), live.past().map((e) => e.head), `seed ${seed}`)
  }
})

test("a reversal naming no known row is ignored", () => {
  const history = createHistory().rebuild([{ seq: 1, op: "a" }, { seq: 2, reverses: 9 }])
  assert.deepEqual(history.past().map((e) => e.op), ["a"])
})
