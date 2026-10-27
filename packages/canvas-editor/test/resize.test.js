// guards: studio/FR-500, BUG-003 -- Shift keeps a resized element's proportions
import { test } from "node:test"
import assert from "node:assert/strict"
import { createDocument } from "./dom.js"
import { createResize, fit } from "../src/gestures/resize.js"

const base = { width: 200, height: 100 }

test("a corner dragged with Shift scales both sides together", () => {
  assert.deepEqual(fit({ ...base, handle: "se", dx: 40, dy: 0, keep: true }), { width: 240, height: 120 })
  assert.deepEqual(fit({ ...base, handle: "se", dx: 0, dy: 30, keep: true }), { width: 260, height: 130 })
  assert.deepEqual(fit({ ...base, handle: "nw", dx: -40, dy: 0, keep: true }), { width: 240, height: 120 })
  assert.deepEqual(fit({ ...base, handle: "ne", dx: 40, dy: -10, keep: true }), { width: 240, height: 120 })
})

test("a corner dragged with Shift can shrink along one axis", () => {
  assert.deepEqual(fit({ ...base, handle: "se", dx: -40, dy: 0, keep: true }), { width: 160, height: 80 })
  assert.deepEqual(fit({ ...base, handle: "se", dx: 0, dy: -20, keep: true }), { width: 160, height: 80 })
  assert.deepEqual(fit({ ...base, handle: "se", dx: -999, dy: 0, keep: true }), { width: 2, height: 1 })
})

test("a corner without Shift moves the two sides on their own", () => {
  assert.deepEqual(fit({ ...base, handle: "se", dx: 40, dy: 5 }), { width: 240, height: 105 })
})

test("an edge dragged with Shift scales the other side", () => {
  assert.deepEqual(fit({ ...base, handle: "e", dx: 40, dy: 99, keep: true }), { width: 240, height: 120 })
  assert.deepEqual(fit({ ...base, handle: "w", dx: -40, dy: 0, keep: true }), { width: 240, height: 120 })
  assert.deepEqual(fit({ ...base, handle: "s", dx: 99, dy: 50, keep: true }), { width: 300, height: 150 })
  assert.deepEqual(fit({ ...base, handle: "n", dx: 0, dy: -50, keep: true }), { width: 300, height: 150 })
})

test("an edge without Shift leaves the other side out", () => {
  assert.deepEqual(fit({ ...base, handle: "e", dx: 40, dy: 0 }), { width: 240, height: undefined })
  assert.deepEqual(fit({ ...base, handle: "n", dx: 0, dy: -20 }), { width: undefined, height: 120 })
})

test("the ratio holds for any drag, and no side falls under one pixel", () => {
  for (const handle of ["nw", "ne", "se", "sw", "n", "e", "s", "w"]) {
    for (let dx = -400; dx <= 400; dx += 37) {
      for (let dy = -400; dy <= 400; dy += 41) {
        const out = fit({ ...base, handle, dx, dy, keep: true })
        assert.ok(out.width >= 1 && out.height >= 1, `${handle} ${dx} ${dy}`)
        if (out.width > 1.5 && out.height > 1.5) {
          assert.ok(Math.abs(out.width / out.height - 2) < 0.02, `${handle} ${dx} ${dy}: ${out.width}x${out.height}`)
        }
      }
    }
  }
})

test("an element with no size is resized freely", () => {
  assert.deepEqual(fit({ width: 0, height: 0, handle: "se", dx: 10, dy: 4, keep: true }), { width: 10, height: 4 })
})

const session = (handle = "se") => {
  const doc = createDocument()
  const el = doc.createElement("div")
  doc.body.appendChild(el)
  doc.defaultView.getComputedStyle = () => ({ width: "200px", height: "100px", position: "static" })
  const states = []
  const overlay = { state: (name, value) => states.push([name, value]) }
  const done = []
  const resize = createResize({ doc, overlay, selected: () => el, onResize: (...args) => done.push(args) })
  const target = { setPointerCapture() {} }
  const pointer = (type, x, y, extra = {}) => doc.defaultView.fire(type, { pointerId: 1, clientX: x, clientY: y, preventDefault() {}, stopImmediatePropagation() {}, ...extra })
  resize.start(handle, { pointerId: 1, clientX: 0, clientY: 0, target, preventDefault() {}, stopPropagation() {} })
  return { el, pointer, done }
}

test("a drag with Shift writes both sides and records both", () => {
  const { el, pointer, done } = session()
  pointer("pointermove", 40, 0, { shiftKey: true })
  assert.equal(el.style.width, "240px")
  assert.equal(el.style.height, "120px")
  pointer("pointerup", 40, 0, { shiftKey: true })
  assert.equal(done.length, 1)
  assert.deepEqual(done[0][1], { width: "240px", height: "120px" })
})

test("releasing Shift mid-drag frees the other side again", () => {
  const { el, pointer, done } = session()
  pointer("pointermove", 40, 0, { shiftKey: true })
  assert.equal(el.style.height, "120px")
  pointer("pointermove", 40, 0, { shiftKey: false })
  assert.equal(el.style.width, "240px")
  assert.equal(el.style.height, "100px")
  pointer("pointerup", 40, 0)
  assert.deepEqual(done[0][1], { width: "240px", height: "100px" })
})

test("an edge drag with Shift writes both sides and without it only its own", () => {
  const held = session("e")
  held.pointer("pointermove", 40, 0, { shiftKey: true })
  held.pointer("pointerup", 40, 0, { shiftKey: true })
  assert.deepEqual(held.done[0][1], { width: "240px", height: "120px" })

  const free = session("e")
  free.pointer("pointermove", 40, 0)
  free.pointer("pointerup", 40, 0)
  assert.deepEqual(free.done[0][1], { width: "240px" })
  assert.ok(!free.el.style.height)
})
