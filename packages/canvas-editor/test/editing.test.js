import { test } from "node:test"
import assert from "node:assert/strict"
import { createDocument, build, markup } from "./dom.js"
import { createText, bearsText } from "../src/gestures/text.js"
import { createEditor } from "../src/core.js"
import * as ops from "../src/ops.js"
import { read } from "../src/segments.js"

const overlay = { host: {}, link() {}, formats() {}, state() {} }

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

test("text whose inline parts carry attributes is text-editable, and a block inside is not", () => {
  const doc = createDocument()
  assert.equal(bearsText(build(doc, PRICE)), true)
  assert.equal(bearsText(build(doc, ["h1", {}, ["span", { class: "x" }, "Only"]])), true)
  assert.equal(bearsText(build(doc, ["p", {}, "a ", ["strong", {}, ["em", { class: "x" }, "b"]]])), true)
  assert.equal(bearsText(build(doc, ["p", {}, "a ", ["div", {}, "b"]])), false)
  assert.equal(bearsText(build(doc, ["p", {}, "a ", ["img", { src: "/x.png" }]])), false)
})

test("typing beside a styled word keeps the word's own element, without its handlers", () => {
  const { el, text, commits } = editing(["h1", {}, "Build ", ["span", { class: "text-primary", onclick: "x()" }, "fast"]])
  text.start(el)
  const input = el.listeners.find((l) => l.type === "beforeinput")
  input.fn({ inputType: "insertText", data: "!", preventDefault() {} })
  text.commit()
  assert.equal(commits.length, 1)
  assert.equal(markup(el), '<h1>!Build <span class="text-primary">fast</span></h1>')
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

test("a refused write is announced as a discarded step", async () => {
  const { editor, doc } = editorOver(["div", { id: "a" }, "x"], {
    commit: () => Promise.resolve({ instruction: "no" })
  })
  const seen = []
  doc.addEventListener("canvas-editor:op", ({ detail }) => seen.push(detail.kind))
  const made = editor.perform(ops.resize("a", { width: "10px" }))
  await made.entry.pending
  assert.deepEqual(seen, ["resize", "discard"])
  assert.equal(editor.history.canUndo(), false)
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

test("an element whose inline parts carry attributes is edited as one sentence", () => {
  const { editor, doc } = editorOver(["p", { id: "p" }, "Only ", ["span", { class: "text-red-600" }, "$9"]])
  assert.equal(editor.editText(doc.body.firstElementChild), true)
})

const press = (doc, target, shiftKey = false) =>
  doc.defaultView.fire("pointerdown", {
    type: "pointerdown",
    target,
    button: 0,
    shiftKey,
    composedPath: () => [target],
    preventDefault() {},
    stopImmediatePropagation() {}
  })

test("shift adds elements to the selection and takes them out again", () => {
  const members = []
  const { doc, editor, find } = editorOver(
    ["div", {}, ["p", { id: "a" }, "a"], ["p", { id: "b" }, "b"], ["p", { id: "c" }, "c"]],
    { selected: (_el, all) => members.push((all || []).map((el) => el.getAttribute("id"))) }
  )
  press(doc, find("a"))
  press(doc, find("b"), true)
  press(doc, find("c"), true)
  assert.deepEqual(editor.selection().map((el) => el.getAttribute("id")), ["a", "b", "c"])
  assert.equal(editor.selected(), find("c"))
  press(doc, find("a"), true)
  assert.deepEqual(members.at(-1), ["b", "c"])
  press(doc, find("b"))
  doc.defaultView.fire("pointerup", { target: find("b"), preventDefault() {}, stopImmediatePropagation() {} })
  assert.deepEqual(members.at(-1), ["b"])
})

test("shift never holds an element beside its own ancestor", () => {
  const { doc, editor, find } = editorOver(["div", { id: "outer" }, ["p", { id: "inner" }, "x"]])
  press(doc, find("outer"))
  press(doc, find("inner"), true)
  assert.deepEqual(editor.selection().map((el) => el.getAttribute("id")), ["inner"])
})

test("a selection opens its toolbar, and the toolbar's remove takes the element out", async () => {
  const doc = createDocument()
  doc.defaultView.requestAnimationFrame = (fn) => { queueMicrotask(fn); return 1 }
  const made = []
  const create = doc.createElement.bind(doc)
  doc.createElement = (name) => { const el = create(name); made.push(el); return el }
  doc.body.appendChild(build(doc, ["div", { id: "a" }, ["p", { id: "b" }, "x"]]))
  const all = (node) => [node, ...node.children.flatMap(all)]
  const editor = createEditor({
    document: doc,
    adapter: {
      address: (el) => el.getAttribute("id"),
      resolve: (id) => all(doc.documentElement).filter((el) => el.getAttribute("id") === id),
      selected() {},
      commit: () => ({ ok: true, head: 1 }),
      revert: () => ({ ok: true, head: 2 })
    }
  })
  editor.attach()
  const host = editor.overlay.host
  const target = all(doc.body).find((el) => el.getAttribute("id") === "b")
  editor.select(target)
  await null
  assert.equal(host.getAttribute("data-toolbar"), "element")
  const remove = made.find((el) => el.dataset.action === "remove")
  remove.fire("click", { preventDefault() {}, stopPropagation() {} })
  assert.equal(all(doc.body).some((el) => el.getAttribute("id") === "b"), false)
})
