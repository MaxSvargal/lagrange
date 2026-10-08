import { test } from "node:test"
import assert from "node:assert/strict"
import { createDocument, build, markup } from "./dom.js"
import { createText, bearsText } from "../src/gestures/text.js"
import { createEditor } from "../src/core.js"
import * as ops from "../src/ops.js"
import { read } from "../src/segments.js"

const overlay = { host: {}, onFormat() {}, formats() {}, state() {} }

const editing = (tree) => {
  const doc = createDocument()
  const el = doc.body.appendChild(build(doc, tree))
  const commits = []
  const text = createText({ doc, overlay, segments: (node) => read(node.childNodes), onCommit: (...args) => commits.push(args) })
  return { doc, el, text, commits }
}

const PRICE = ["p", {}, "Only ", ["span", { class: "text-red-600" }, "$9"], " today"]

test("discarding a text edit restores the element's own markup", () => {
  const { el, text } = editing(PRICE)
  const before = markup(el)
  text.start(el)
  text.discard()
  assert.equal(markup(el), before)
})

test("committing an unchanged text edit restores the element's own markup and records nothing", () => {
  const { el, text, commits } = editing(PRICE)
  const before = markup(el)
  text.start(el)
  text.commit()
  assert.equal(markup(el), before)
  assert.deepEqual(commits, [])
})

test("committing a typed change writes and records it", () => {
  const { el, text, commits } = editing(["p", {}, "Hi"])
  text.start(el)
  const input = el.listeners.find((l) => l.type === "beforeinput")
  input.fn({ inputType: "insertText", data: "!", preventDefault() {} })
  text.commit()
  assert.equal(commits.length, 1)
  assert.equal(markup(el), "<p>!Hi</p>")
})

test("text whose inline parts carry attributes is not text-editable", () => {
  const doc = createDocument()
  assert.equal(bearsText(build(doc, PRICE)), false)
  assert.equal(bearsText(build(doc, ["p", {}, "a ", ["strong", {}, ["em", { class: "x" }, "b"]]])), false)
  assert.equal(bearsText(build(doc, ["p", {}, "a ", ["a", { href: "/x" }, ["strong", {}, "b"]]])), true)
  assert.equal(bearsText(build(doc, ["p", {}, "a ", ["span", { "data-locked": "<x/>", class: "chip" }, "x"]])), true)
})

const editorOver = (tree, overrides = {}) => {
  const doc = createDocument()
  doc.body.appendChild(build(doc, tree))
  const all = (node) => [node, ...node.children.flatMap(all)]
  const calls = { selected: [], revert: [], address: 0 }
  const adapter = {
    address: (el) => { calls.address += 1; return el.getAttribute("id") },
    resolve: (id) => all(doc.documentElement).filter((el) => el.getAttribute("id") === id),
    selected: (el) => calls.selected.push(el),
    commit: () => ({ ok: true, head: 1 }),
    revert: (entry) => { calls.revert.push(entry); return { ok: true, head: 2 } },
    ...overrides
  }
  const editor = createEditor({ document: doc, adapter })
  editor.attach()
  return { doc, editor, calls, find: (id) => adapter.resolve(id)[0] }
}

test("a silent selection is not reported back to the adapter", () => {
  const { editor, calls, find } = editorOver(["div", { id: "a" }, "x"])
  editor.select(find("a"), { silent: true })
  assert.equal(editor.selected(), find("a"))
  assert.deepEqual(calls.selected, [])
  editor.select(null)
  assert.deepEqual(calls.selected, [null])
})

test("undoing a step whose write was refused sends no reversal", async () => {
  let refuse
  const { editor, calls } = editorOver(["div", { id: "a" }, "x"], {
    commit: () => new Promise((resolve) => { refuse = () => resolve({ instruction: "no" }) })
  })
  editor.perform(ops.resize("a", { width: "10px" }))
  const undone = editor.undo()
  refuse()
  await undone
  assert.deepEqual(calls.revert, [])
})

test("a pointer resting on the same target does no work", () => {
  const { doc, calls, find } = editorOver(["div", { id: "a" }, ["span", {}, "x"]])
  const target = find("a").firstElementChild
  const move = { type: "pointermove", target, composedPath: () => [target] }
  doc.defaultView.fire("pointermove", move)
  const counted = calls.address
  doc.defaultView.fire("pointermove", move)
  assert.equal(calls.address, counted)
})

test("an element whose inline parts carry attributes refuses text editing", () => {
  const { editor, doc } = editorOver(["p", { id: "p" }, "Only ", ["span", { class: "text-red-600" }, "$9"]])
  assert.equal(editor.editText(doc.body.firstElementChild), false)
})
