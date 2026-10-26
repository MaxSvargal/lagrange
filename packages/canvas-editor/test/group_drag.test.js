// guards: studio/FR-502, studio/FR-503, BUG-013, BUG-009 -- a selection moves as one step; an element can go back where it came from
import { test } from "node:test"
import assert from "node:assert/strict"
import { createDocument, build } from "./dom.js"
import { createEditor } from "../src/core.js"

const all = (node) => [node, ...node.children.flatMap(all)]

// A page of `tree` under the body. `at` answers what lies under a point:
// the ids, innermost first.
const page = (tree, at = () => ["body"]) => {
  const doc = createDocument()
  doc.defaultView.requestAnimationFrame = () => 1
  doc.body.setAttribute("id", "body")
  doc.body.appendChild(build(doc, tree))
  const find = (id) => all(doc.documentElement).find((el) => el.getAttribute("id") === id)
  doc.elementsFromPoint = (x, y) => [...at(x, y).map(find), doc.documentElement]
  doc.defaultView.getComputedStyle = () => ({ position: "static", display: "block" })
  for (const el of all(doc.body)) {
    el.getBoundingClientRect = () => {
      if (["box", "card"].includes(el.getAttribute("id"))) { return { left: 0, top: 60, width: 200, height: 100, right: 200, bottom: 160 } }
      const index = el.parentElement ? el.parentElement.children.indexOf(el) : 0
      return { left: 10, top: 10 + index * 40, width: 100, height: 30, right: 110, bottom: 40 + index * 40 }
    }
  }
  const sent = []
  const editor = createEditor({
    document: doc,
    adapter: {
      address: (el) => el.getAttribute("id"),
      resolve: (id) => all(doc.documentElement).filter((el) => el.getAttribute("id") === id),
      commit: (op) => { sent.push(op); return { ok: true } },
      revert: () => ({ ok: true })
    }
  })
  editor.attach()
  const view = doc.defaultView
  const event = (el, extra = {}) => ({ target: el, button: 0, pointerId: 1, clientX: 20, clientY: 20, preventDefault() {}, stopImmediatePropagation() {}, stopPropagation() {}, ...extra })
  const press = (id, extra) => view.fire("pointerdown", event(find(id), extra))
  const move = (x, y) => view.fire("pointermove", event(find("body"), { clientX: x, clientY: y }))
  const release = () => view.fire("pointerup", event(find("body")))
  const ids = (id) => find(id).children.map((c) => c.getAttribute("id"))
  return { doc, editor, find, press, move, release, ids, sent, host: editor.overlay.host }
}

const list = ["main", { id: "main" },
  ["p", { id: "a" }, "a"], ["p", { id: "x" }, "x"], ["p", { id: "b" }, "b"], ["p", { id: "c" }, "c"],
  ["section", { id: "box" }]]

const grab = (p, ids, last) => {
  p.editor.select(p.find(ids[0]))
  for (const id of ids.slice(1)) { p.press(id, { shiftKey: true }) }
  p.press(last)
}

test("dragging one of a selection moves every selected element, in order, as one step", () => {
  const p = page(list, () => ["box", "main", "body"])
  grab(p, ["a", "b", "c"], "b")
  assert.deepEqual(p.editor.selection().map((el) => el.getAttribute("id")).sort(), ["a", "b", "c"])
  p.move(80, 80)
  p.move(80, 100)
  p.release()
  assert.deepEqual(p.ids("box"), ["a", "b", "c"])
  assert.deepEqual(p.ids("main"), ["x", "box"])
  assert.equal(p.editor.history.past().length, 3)

  p.editor.undo()
  assert.deepEqual(p.ids("main"), ["a", "x", "b", "c", "box"])
  assert.deepEqual(p.ids("box"), [])
  assert.equal(p.editor.history.canUndo(), false)

  p.editor.redo()
  assert.deepEqual(p.ids("box"), ["a", "b", "c"])
  assert.equal(p.editor.history.canRedo(), false)
})

test("the selection survives the press and is still the selection after the move", () => {
  const p = page(list, () => ["box", "main", "body"])
  grab(p, ["a", "c"], "a")
  p.move(80, 80)
  p.release()
  assert.equal(p.editor.selection().length, 2)
})

test("a selection dropped among siblings keeps its order before the slot's neighbour", () => {
  const rect = (el) => {
    const index = el.parentElement.children.indexOf(el)
    return { left: 10, top: 10 + index * 40, width: 100, height: 30, right: 110, bottom: 40 + index * 40 }
  }
  const p = page(list, () => ["main", "body"])
  for (const el of all(p.doc.body)) { if (el.parentElement) { el.getBoundingClientRect = () => rect(el) } }
  grab(p, ["a", "c"], "c")
  // The pointer sits over x's lower half: the slot is after x, before b.
  p.move(50, 66)
  p.release()
  assert.deepEqual(p.ids("main"), ["x", "a", "c", "b", "box"])
})

test("a press on a selected element that does not move collapses the selection to it", () => {
  const p = page(list)
  grab(p, ["a", "b"], "b")
  p.release()
  assert.equal(p.editor.selection().length, 1)
  assert.equal(p.editor.selected().getAttribute("id"), "b")
})

test("a press on an element outside the selection selects it alone", () => {
  const p = page(list)
  grab(p, ["a", "b"], "c")
  assert.deepEqual(p.editor.selection().map((el) => el.getAttribute("id")), ["c"])
})

test("a lone element still moves as one op", () => {
  const p = page(list, () => ["box", "main", "body"])
  p.editor.select(p.find("a"))
  p.press("a")
  p.move(80, 80)
  p.release()
  assert.deepEqual(p.ids("box"), ["a"])
  assert.equal(p.editor.history.past().length, 1)
  assert.equal(p.sent.length, 1)
})

const card = ["main", { id: "main" },
  ["div", { id: "card" }, "Come in without signing up", ["span", { id: "chip" }, "Guest"]],
  ["div", { id: "label" }, "Only words"],
  ["section", { id: "box" }]]

test("an element dragged out of a card can be dragged back into the card (BUG-009)", () => {
  let under = ["box", "main", "body"]
  const p = page(card, () => under)
  p.press("chip")
  p.move(80, 80)
  p.release()
  assert.deepEqual(p.ids("box"), ["chip"])
  assert.deepEqual(p.ids("card"), [])

  under = ["card", "main", "body"]
  p.press("chip")
  p.move(80, 100)
  assert.equal(p.host.getAttribute("data-drop-container"), "card")
  assert.notEqual(p.host.getAttribute("data-drop-line"), null)
  p.release()
  assert.deepEqual(p.ids("card"), ["chip"])
})

test("a card that only holds words takes back the element that is in it now", () => {
  const p = page(["main", { id: "main" }, ["div", { id: "card" }, ["span", { id: "chip" }, "Guest"]]], () => ["card", "main", "body"])
  p.press("chip")
  p.move(80, 100)
  assert.equal(p.host.getAttribute("data-drop-container"), "card")
  p.release()
})

test("a text block the element never belonged to is still dropped beside", () => {
  const p = page(card, () => ["label", "main", "body"])
  p.press("chip")
  p.move(80, 100)
  assert.equal(p.host.getAttribute("data-drop-container"), "main")
  p.release()
})
