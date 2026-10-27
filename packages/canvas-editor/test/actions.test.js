import { test } from "node:test"
import assert from "node:assert/strict"
import { createDocument, build } from "./dom.js"
import { createEditor } from "../src/core.js"

const REGENERATE = {
  id: "regenerate",
  label: "Regenerate",
  icon: "sparkle",
  prompt: { placeholder: "Describe the change", choices: [{ id: "edit", label: "Edit this image" }, { id: "new", label: "New image" }], initial: "edit" }
}

const over = (act = () => ({ ok: true })) => {
  const doc = createDocument()
  doc.defaultView.requestAnimationFrame = (fn) => { queueMicrotask(fn); return 1 }
  const made = []
  const create = doc.createElement.bind(doc)
  doc.createElement = (name) => { const el = create(name); made.push(el); return el }
  doc.body.appendChild(build(doc, ["main", { id: "main" }, ["img", { id: "hero", src: "/a.png" }], ["p", { id: "para" }, "words"]]))
  const all = (node) => [node, ...node.children.flatMap(all)]
  const find = (id) => all(doc.documentElement).find((el) => el.getAttribute("id") === id)
  const acted = []
  const editor = createEditor({
    document: doc,
    adapter: {
      address: (el) => el.getAttribute("id"),
      resolve: (id) => all(doc.documentElement).filter((el) => el.getAttribute("id") === id),
      actions: (el) => (el.localName === "img" ? [REGENERATE] : []),
      act: (...args) => { acted.push(args); return act(...args) },
      commit: () => ({ ok: true }),
      revert: () => ({ ok: true })
    }
  })
  editor.attach()
  const host = editor.overlay.host
  const button = (id) => made.find((el) => el.dataset && el.dataset.hostAction === id)
  const send = () => made.find((el) => el.className === "send")
  const field = () => made.find((el) => el.localName === "textarea")
  const press = (el) => el.fire("click", { preventDefault() {}, stopPropagation() {} })
  const key = (el, key, mods = {}) => el.fire("keydown", { key, ...mods, preventDefault() {}, stopPropagation() {} })
  const type = (text) => { field().value = text; field().fire("input", {}) }
  return { doc, editor, host, find, acted, button, send, field, press, key, type }
}

const tick = () => new Promise((resolve) => setTimeout(resolve, 0))

test("an image offers the host's action and a paragraph does not", async () => {
  const { editor, host, find } = over()
  editor.select(find("hero"))
  await tick()
  assert.equal(host.getAttribute("data-actions"), "regenerate")
  assert.notEqual(host.getAttribute("data-action-regenerate"), null)
  editor.select(find("para"))
  await tick()
  assert.equal(host.getAttribute("data-actions"), null)
  assert.equal(host.getAttribute("data-action-regenerate"), null)
})

test("Enter hands the host the element, the text and the choice", async () => {
  const { editor, host, find, acted, button, field, press, key, type } = over()
  editor.select(find("hero"))
  await tick()
  press(button("regenerate"))
  assert.equal(host.getAttribute("data-prompt"), "regenerate")
  assert.equal(host.getAttribute("data-prompt-choice"), "edit")
  type("warmer, golden hour")
  key(field(), "Enter")
  assert.equal(acted.length, 1)
  const [id, el, input] = acted[0]
  assert.equal(id, "regenerate")
  assert.equal(el, find("hero"))
  assert.deepEqual(input, { text: "warmer, golden hour", choice: "edit" })
  assert.equal(host.getAttribute("data-prompt"), null)
})

test("Enter with no sentence still sends, and Shift+Enter does not", async () => {
  const { editor, host, find, acted, button, field, press, key } = over()
  editor.select(find("hero"))
  await tick()
  press(button("regenerate"))
  key(field(), "Enter", { shiftKey: true })
  assert.equal(acted.length, 0)
  assert.equal(host.getAttribute("data-prompt"), "regenerate")
  key(field(), "Enter")
  assert.equal(acted.length, 1)
  assert.deepEqual(acted[0][2], { text: "", choice: "edit" })
})

test("the Send button sends the sentence", async () => {
  const { editor, find, acted, button, send, press, type } = over()
  editor.select(find("hero"))
  await tick()
  press(button("regenerate"))
  type("cooler light")
  press(send())
  assert.deepEqual(acted[0][2], { text: "cooler light", choice: "edit" })
})

test("Escape closes the dropdown and keeps the typed text for that element", async () => {
  const { editor, host, find, acted, button, field, press, key, type } = over()
  editor.select(find("hero"))
  await tick()
  press(button("regenerate"))
  type("a quieter sky")
  key(field(), "Escape")
  assert.equal(host.getAttribute("data-prompt"), null)
  assert.equal(acted.length, 0)
  press(button("regenerate"))
  assert.equal(field().value, "a quieter sky")
  assert.equal(host.getAttribute("data-prompt-text"), "a quieter sky")
})

test("an instruction reopens the dropdown with the text and says why", async () => {
  const { editor, host, find, button, field, press, key, type } = over(() => Promise.resolve({ instruction: "The request was declined." }))
  editor.select(find("hero"))
  await tick()
  press(button("regenerate"))
  type("something refused")
  key(field(), "Enter", { ctrlKey: true })
  await tick()
  assert.equal(host.getAttribute("data-prompt"), "regenerate")
  assert.equal(host.getAttribute("data-prompt-text"), "something refused")
  assert.equal(host.getAttribute("data-prompt-notice"), "The request was declined.")
})

test("a pending element is veiled, stays selectable, and clears", async () => {
  const { editor, host, find } = over()
  editor.setPending(find("hero"), true)
  await tick()
  assert.equal(host.getAttribute("data-pending"), "hero")
  editor.select(find("hero"))
  assert.equal(editor.selected(), find("hero"))
  editor.setPending("hero", false)
  await tick()
  assert.equal(host.getAttribute("data-pending"), null)
})

test("selecting another element closes the dropdown", async () => {
  const { editor, host, find, button, press } = over()
  editor.select(find("hero"))
  await tick()
  press(button("regenerate"))
  editor.select(find("para"))
  await tick()
  assert.equal(host.getAttribute("data-prompt"), null)
})
