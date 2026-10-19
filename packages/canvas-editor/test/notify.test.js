import { test } from "node:test"
import assert from "node:assert/strict"
import { createDocument, build } from "./dom.js"
import { createEditor } from "../src/core.js"

const SWAP = { id: "swap", label: "Swap", icon: "image" }

const over = (notify) => {
  const doc = createDocument()
  doc.defaultView.requestAnimationFrame = (fn) => { queueMicrotask(fn); return 1 }
  const made = []
  const create = doc.createElement.bind(doc)
  doc.createElement = (name) => { const el = create(name); made.push(el); return el }
  doc.body.appendChild(build(doc, ["main", { id: "main" }, ["img", { id: "hero", src: "/a.png" }]]))
  const all = (node) => [node, ...node.children.flatMap(all)]
  const find = (id) => all(doc.documentElement).find((el) => el.getAttribute("id") === id)
  const editor = createEditor({
    document: doc,
    notify,
    adapter: {
      address: (el) => el.getAttribute("id"),
      resolve: (id) => all(doc.documentElement).filter((el) => el.getAttribute("id") === id),
      actions: () => [SWAP],
      act: () => ({ instruction: "photo.svg is an SVG, and SVG files are not accepted." }),
      commit: () => ({ ok: true }),
      revert: () => ({ ok: true })
    }
  })
  editor.attach()
  const button = () => made.find((el) => el.dataset && el.dataset.hostAction === "swap")
  const press = (el) => el.fire("click", { preventDefault() {}, stopPropagation() {} })
  return { editor, host: editor.overlay.host, find, button, press }
}

const tick = () => new Promise((resolve) => setTimeout(resolve, 0))

test("a refusal goes to the host's notify and not to the frame's own notice", async () => {
  const said = []
  const { editor, host, find, button, press } = over((text) => said.push(text))
  editor.select(find("hero"))
  await tick()
  press(button())
  await tick()
  assert.deepEqual(said, ["photo.svg is an SVG, and SVG files are not accepted."])
  assert.equal(host.getAttribute("data-notice"), null)
})

test("without notify the frame draws the refusal itself", async () => {
  const { editor, host, find, button, press } = over(undefined)
  editor.select(find("hero"))
  await tick()
  press(button())
  await tick()
  assert.equal(host.getAttribute("data-notice"), "photo.svg is an SVG, and SVG files are not accepted.")
})
