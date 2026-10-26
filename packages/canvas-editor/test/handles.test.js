// guards: studio/FR-501, BUG-011 -- the handles of a small element never hide it
import { test } from "node:test"
import assert from "node:assert/strict"
import { createDocument } from "./dom.js"
import { createOverlay, handleLayout, HANDLES, HANDLE_SIZE } from "../src/overlay.js"
import { random } from "./tree.js"

const rect = (left, top, width, height) => ({ left, top, width, height })

const covers = (box, [x, y], size) =>
  x + size / 2 > box.left && x - size / 2 < box.left + box.width &&
  y + size / 2 > box.top && y - size / 2 < box.top + box.height

test("a large element keeps eight full-size handles centred on its border", () => {
  const layout = handleLayout(rect(100, 100, 200, 100))
  assert.equal(layout.size, HANDLE_SIZE)
  assert.equal(layout.outside, false)
  assert.deepEqual(Object.keys(layout.points).sort(), [...HANDLES].sort())
  assert.deepEqual(layout.points.nw, [100, 100])
  assert.deepEqual(layout.points.se, [300, 200])
  assert.deepEqual(layout.points.e, [300, 150])
})

test("a small element's handles are smaller and stand clear of its box", () => {
  const box = rect(100, 100, 12, 12)
  const layout = handleLayout(box)
  assert.ok(layout.size < HANDLE_SIZE)
  assert.equal(layout.outside, true)
  for (const point of Object.values(layout.points)) {
    assert.equal(covers(box, point, layout.size), false, `${point} covers the box`)
  }
})

test("an edge handle is left out when its side cannot hold one", () => {
  const thin = handleLayout(rect(0, 0, 200, 10))
  assert.ok(thin.points.n && thin.points.s)
  assert.equal(thin.points.e, undefined)
  assert.equal(thin.points.w, undefined)
  assert.ok(thin.points.nw && thin.points.ne && thin.points.se && thin.points.sw)
})

test("no handle covers any element whose smaller side is under the threshold", () => {
  for (let seed = 1; seed <= 300; seed++) {
    const rand = random(seed)
    const box = rect(rand.int(0, 500), rand.int(0, 500), rand.int(1, 400), rand.int(1, 400))
    const layout = handleLayout(box)
    if (Math.min(box.width, box.height) >= 32) { continue }
    for (const [name, point] of Object.entries(layout.points)) {
      assert.equal(covers(box, point, layout.size), false, `seed ${seed}: ${name} covers ${JSON.stringify(box)}`)
    }
  }
})

test("a handle is never larger than the element's smaller side", () => {
  for (const side of [1, 4, 8, 12, 20, 31, 32, 64]) {
    const { size } = handleLayout(rect(0, 0, side, side))
    assert.ok(size <= HANDLE_SIZE)
    assert.ok(side < 8 || size <= side, `${side}: ${size}`)
  }
})

test("the overlay draws the handles the layout names", () => {
  const doc = createDocument()
  const overlay = createOverlay(doc)
  overlay.select(rect(10, 10, 200, 100), "div", "a")
  assert.equal(overlay.host.getAttribute("data-handles"), "8")
  assert.equal(overlay.host.getAttribute("data-handle-size"), String(HANDLE_SIZE))
  assert.equal(overlay.host.getAttribute("data-handles-outside"), null)

  overlay.select(rect(10, 10, 12, 12), "span", "b")
  assert.equal(overlay.host.getAttribute("data-handles"), "4")
  assert.equal(overlay.host.getAttribute("data-handles-outside"), "")
  assert.ok(Number(overlay.host.getAttribute("data-handle-size")) < HANDLE_SIZE)

  overlay.select(rect(10, 10, 12, 12), "span", "b", { resizable: false })
  assert.equal(overlay.host.getAttribute("data-handles"), null)
})
