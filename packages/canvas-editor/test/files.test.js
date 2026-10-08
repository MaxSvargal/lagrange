import { test } from "node:test"
import assert from "node:assert/strict"
import { createDocument, build } from "./dom.js"
import { createEditor } from "../src/core.js"
import { resolveFileDrop } from "../src/drop.js"

const rect = (left, top, width, height) => ({ left, top, width, height, right: left + width, bottom: top + height })

test("a file over an image replaces it", () => {
  const box = { image: true, rect: rect(0, 0, 100, 100), parent: { rect: rect(0, 0, 400, 400), layout: {} }, index: 2 }
  assert.equal(resolveFileDrop({ x: 50, y: 50 }, box).replace, true)
})

test("a file elsewhere goes before or after the element under it, whichever side is nearer", () => {
  const parent = { rect: rect(0, 0, 400, 400), layout: { display: "block" } }
  const heading = { rect: rect(0, 100, 400, 60), parent, index: 0 }
  assert.equal(resolveFileDrop({ x: 200, y: 150 }, heading).index, 1)
  assert.equal(resolveFileDrop({ x: 200, y: 110 }, heading).index, 0)
  assert.equal(resolveFileDrop({ x: 200, y: 150 }, heading).box, parent)
  const row = { rect: rect(0, 0, 400, 100), layout: { display: "flex", direction: "row" } }
  const cell = { rect: rect(100, 0, 100, 100), parent: row, index: 1 }
  assert.equal(resolveFileDrop({ x: 190, y: 10 }, cell).index, 2)
  assert.equal(resolveFileDrop({ x: 110, y: 90 }, cell).index, 1)
})

const over = () => {
  const doc = createDocument()
  doc.defaultView.requestAnimationFrame = (fn) => { queueMicrotask(fn); return 1 }
  doc.body.appendChild(build(doc, ["main", { id: "main" }, ["section", { id: "section" }, ["h2", { id: "heading" }, "Loaves"], ["p", { id: "para" }, "words"], ["img", { id: "product", src: "/a.png" }]]]))
  const all = (node) => [node, ...node.children.flatMap(all)]
  const find = (id) => all(doc.documentElement).find((el) => el.getAttribute("id") === id)
  const placed = []
  const editor = createEditor({
    document: doc,
    adapter: {
      address: (el) => el.getAttribute("id"),
      resolve: (id) => all(doc.documentElement).filter((el) => el.getAttribute("id") === id),
      files: (list, target) => { placed.push({ list, target }); return { ok: true } },
      commit: () => ({ ok: true }),
      revert: () => ({ ok: true })
    }
  })
  editor.attach()
  return { doc, editor, find, placed, view: doc.defaultView, host: editor.overlay.host }
}

const file = { name: "photo.png", type: "image/png" }
const event = (extra) => ({ preventDefault() {}, stopImmediatePropagation() {}, ...extra })
const pasting = (files) => event({ clipboardData: { files, types: ["Files"] } })

test("paste with an image selected replaces it", () => {
  const { editor, find, placed, view } = over()
  editor.select(find("product"))
  view.fire("paste", pasting([file]))
  assert.equal(placed[0].target.replace, find("product"))
})

test("paste with another element selected inserts after it", () => {
  const { editor, find, placed, view } = over()
  editor.select(find("para"))
  view.fire("paste", pasting([file]))
  assert.deepEqual(placed[0].target.insert, { parent: find("section"), index: 2 })
})

test("paste with nothing selected ends the page's main content", () => {
  const { find, placed, view } = over()
  view.fire("paste", pasting([file]))
  assert.deepEqual(placed[0].target.insert, { parent: find("main"), index: 1 })
})

test("paste with no files is left alone", () => {
  const { editor, find, placed, view } = over()
  editor.select(find("para"))
  view.fire("paste", pasting([]))
  assert.equal(placed.length, 0)
})

test("paste into text being edited is the text's", () => {
  const { editor, find, placed, view } = over()
  editor.editText(find("para"))
  view.fire("paste", pasting([file]))
  assert.equal(placed.length, 0)
})

test("a file dragged over an image outlines it, and dropping replaces it", () => {
  const { doc, find, placed, view, host } = over()
  doc.elementsFromPoint = () => [find("product"), find("section")]
  const data = { types: ["Files"], files: [file] }
  view.fire("dragover", event({ clientX: 10, clientY: 10, dataTransfer: data }))
  assert.equal(host.getAttribute("data-drop-replace"), "product")
  view.fire("drop", event({ clientX: 10, clientY: 10, dataTransfer: data }))
  assert.equal(host.getAttribute("data-drop-replace"), null)
  assert.equal(placed[0].target.replace, find("product"))
})

test("a dragged element is not a file and is left to the drag gesture", () => {
  const { doc, find, placed, view, host } = over()
  doc.elementsFromPoint = () => [find("product")]
  view.fire("dragover", event({ clientX: 10, clientY: 10, dataTransfer: { types: ["text/plain"], files: [] } }))
  assert.equal(host.getAttribute("data-drop-replace"), null)
  assert.equal(placed.length, 0)
})
