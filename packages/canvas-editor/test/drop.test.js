import { test } from "node:test"
import assert from "node:assert/strict"
import { resolveDrop } from "../src/drop.js"
import { random } from "./tree.js"

const rect = (left, top, width, height) => ({ left, top, width, height })

// A container 400x400 at (100, 100) with `n` children laid out in a row or a column.
const laidOut = (n, horizontal, layout = {}) => ({
  rect: rect(100, 100, 400, 400),
  layout: { display: "flex", direction: horizontal ? "row" : "column", ...layout },
  children: Array.from({ length: n }, (_, i) => ({
    index: i,
    rect: horizontal ? rect(120 + i * 60, 120, 50, 50) : rect(120, 120 + i * 60, 50, 50)
  })),
  parent: null,
  index: 0
})

test("the slot index is monotone in the pointer's main-axis position", () => {
  for (let seed = 1; seed <= 300; seed++) {
    const rand = random(seed)
    const horizontal = rand() < 0.5
    const box = laidOut(rand.int(0, 5), horizontal)
    const positions = Array.from({ length: 20 }, () => rand.int(110, 490)).sort((a, b) => a - b)
    const indexes = positions.map((p) =>
      resolveDrop(horizontal ? { x: p, y: 140 } : { x: 140, y: p }, box).index)
    for (let i = 1; i < indexes.length; i++) {
      assert.ok(indexes[i] >= indexes[i - 1], `seed ${seed}: ${indexes}`)
    }
    assert.ok(indexes.every((i) => i >= 0 && i <= box.children.length))
  }
})

test("a row's line is vertical, between the two children", () => {
  const drop = resolveDrop({ x: 200, y: 140 }, laidOut(3, true))
  assert.equal(drop.index, 1)
  assert.equal(drop.axis, "x")
  assert.equal(drop.line.x1, 180)
  assert.equal(drop.line.x1, drop.line.x2)
})

test("a row's line spans its content box, not its padding", () => {
  const box = { ...laidOut(3, true), content: rect(120, 120, 360, 360) }
  const drop = resolveDrop({ x: 200, y: 140 }, box)
  assert.deepEqual([drop.line.y1, drop.line.y2], [120, 480])
})

test("a column's line is horizontal", () => {
  const drop = resolveDrop({ x: 140, y: 260 }, laidOut(3, false))
  assert.equal(drop.index, 2)
  assert.equal(drop.axis, "y")
  assert.equal(drop.line.y1, drop.line.y2)
})

test("right-to-left flips a row", () => {
  const box = laidOut(3, true, { rtl: true })
  box.children = box.children.map((c, i) => ({ ...c, rect: rect(430 - i * 60, 120, 50, 50) }))
  assert.equal(resolveDrop({ x: 470, y: 140 }, box).index, 0)
  assert.equal(resolveDrop({ x: 400, y: 140 }, box).index, 1)
  assert.equal(resolveDrop({ x: 200, y: 140 }, box).index, 3)
})

test("row-reverse reads like right-to-left", () => {
  const box = laidOut(2, true, { direction: "row-reverse" })
  box.children = box.children.map((c, i) => ({ ...c, rect: rect(430 - i * 60, 120, 50, 50) }))
  assert.equal(resolveDrop({ x: 470, y: 140 }, box).index, 0)
})

test("a wrapped row picks the line by its cross axis first", () => {
  const box = laidOut(0, true, { wrap: "wrap" })
  box.children = [
    { index: 0, rect: rect(120, 120, 150, 50) },
    { index: 1, rect: rect(280, 120, 150, 50) },
    { index: 2, rect: rect(120, 180, 150, 50) },
    { index: 3, rect: rect(280, 180, 150, 50) }
  ]
  const drop = resolveDrop({ x: 130, y: 200 }, box)
  assert.equal(drop.index, 2)
  assert.equal(drop.line.y1, 180)
  assert.equal(resolveDrop({ x: 470, y: 140 }, box).index, 2)
})

test("a grid takes the nearest cell", () => {
  const box = {
    rect: rect(0, 0, 300, 300),
    layout: { display: "grid" },
    children: [0, 1, 2, 3].map((i) => ({ index: i, rect: rect((i % 2) * 150 + 10, Math.floor(i / 2) * 150 + 10, 130, 130) })),
    parent: null
  }
  assert.equal(resolveDrop({ x: 200, y: 200 }, box).index, 3)
  assert.equal(resolveDrop({ x: 260, y: 200 }, box).index, 4)
  assert.equal(resolveDrop({ x: 30, y: 200 }, box).index, 2)
})

test("block flow uses vertical midpoints", () => {
  const box = { ...laidOut(3, false), layout: { display: "block" } }
  assert.equal(resolveDrop({ x: 140, y: 150 }, box).index, 1)
})

test("inline flow places the line on the line box", () => {
  const box = { ...laidOut(3, true), layout: { display: "inline" } }
  const drop = resolveDrop({ x: 150, y: 140 }, box)
  assert.equal(drop.axis, "x")
  assert.equal(drop.line.y1, 120)
})

test("the edge zone places the element beside the container, in its parent", () => {
  const parent = { rect: rect(0, 0, 600, 600), layout: { display: "block" }, children: [], parent: null }
  const box = { ...laidOut(2, true), parent, index: 3 }
  const top = resolveDrop({ x: 300, y: 103 }, box)
  assert.equal(top.box, parent)
  assert.equal(top.index, 3)
  assert.equal(top.edge, true)
  assert.equal(resolveDrop({ x: 300, y: 497 }, box).index, 4)
})

test("a point in the edge zone but over a child flush with it stays inside", () => {
  const parent = { rect: rect(0, 0, 600, 600), layout: { display: "block" }, children: [], parent: null }
  const box = { rect: rect(100, 100, 400, 400), layout: { display: "block" }, parent, index: 3,
    children: [{ index: 0, rect: rect(100, 100, 400, 40) }, { index: 1, rect: rect(100, 160, 400, 40) }] }
  const drop = resolveDrop({ x: 300, y: 104 }, box)
  assert.equal(drop.box, box)
  assert.equal(drop.index, 0)
})

test("positioned children do not count", () => {
  const box = laidOut(3, true)
  box.children[0].positioned = true
  assert.equal(resolveDrop({ x: 130, y: 140 }, box).index, 1)
})

test("an empty container takes the element at index 0", () => {
  assert.equal(resolveDrop({ x: 300, y: 300 }, laidOut(0, false)).index, 0)
})
