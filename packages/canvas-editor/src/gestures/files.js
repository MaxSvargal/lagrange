// Image files dragged from the desktop or pasted: where each would go, shown
// while dragging, then handed to the host. Inactive while text is edited.
import { resolveFileDrop } from "../drop.js"

const fileDrag = (event) => {
  const types = event.dataTransfer && event.dataTransfer.types
  return Boolean(types) && Array.from(types).includes("Files")
}

const filesOf = (data) => (data && data.files ? Array.from(data.files) : [])

export function createFiles({ doc, overlay, address, editable, editing, selected, onFiles }) {
  const view = doc.defaultView
  let shown = false

  const layout = (el) => {
    const cs = view.getComputedStyle(el)
    return { display: cs.display, direction: cs.flexDirection, wrap: cs.flexWrap, rtl: cs.direction === "rtl", flow: cs.gridAutoFlow }
  }

  const siblings = (el) => Array.from(el.children).filter((c) => c !== overlay.host)

  const under = (x, y) => {
    for (const el of doc.elementsFromPoint(x, y)) {
      if (el === overlay.host || el === doc.documentElement) { continue }
      let at = el
      while (at && at !== doc.body && !editable(at)) { at = at.parentElement }
      if (at) { return at }
    }
    return doc.body
  }

  const box = (el) => {
    const parentEl = el === doc.body ? null : el.parentElement
    const rect = el.getBoundingClientRect()
    return {
      el,
      rect,
      image: el.localName === "img",
      layout: layout(el),
      children: el === doc.body ? siblings(el).map((c, index) => ({ el: c, index, rect: c.getBoundingClientRect() })) : [],
      parent: parentEl && (parentEl === doc.body || editable(parentEl))
        ? { el: parentEl, rect: parentEl.getBoundingClientRect(), layout: layout(parentEl) }
        : null,
      index: parentEl ? siblings(parentEl).indexOf(el) : 0
    }
  }

  // `{replace: el}` or `{insert: {parent, index}}`, with what to draw.
  const targetAt = (x, y) => {
    const slot = resolveFileDrop({ x, y }, box(under(x, y)))
    if (slot.replace) { return { replace: slot.box.el, rect: slot.box.rect } }
    return { insert: { parent: slot.box.el, index: slot.index }, rect: slot.box.el.getBoundingClientRect(), line: slot.line, axis: slot.axis }
  }

  const show = (target) => {
    shown = true
    if (target.replace) {
      overlay.drop(target.rect, null, null)
      overlay.state("drop-replace", address(target.replace) ?? "")
      return
    }
    overlay.state("drop-replace", null)
    overlay.drop(target.rect, target.line, { address: address(target.insert.parent), index: target.insert.index, axis: target.axis })
  }

  const hide = () => {
    if (!shown) { return }
    shown = false
    overlay.drop(null, null, null)
    overlay.state("drop-replace", null)
  }

  const over = (event) => {
    if (editing() || !fileDrag(event)) { return }
    event.preventDefault()
    if (event.dataTransfer) { event.dataTransfer.dropEffect = "copy" }
    show(targetAt(event.clientX, event.clientY))
  }

  const leave = (event) => {
    if (fileDrag(event) && !event.relatedTarget) { hide() }
  }

  const dropped = (event) => {
    if (editing() || !fileDrag(event)) { return }
    event.preventDefault()
    event.stopImmediatePropagation()
    const target = targetAt(event.clientX, event.clientY)
    hide()
    const files = filesOf(event.dataTransfer)
    if (files.length > 0) { onFiles(files, target.replace ? { replace: target.replace } : { insert: target.insert }) }
  }

  const main = () => {
    const walk = (el) => {
      if (el.localName === "main") { return el }
      for (const child of el.children) { const found = walk(child); if (found) { return found } }
      return null
    }
    return walk(doc.body) || doc.body
  }

  // A selected image is replaced; after any other selected element the file
  // is inserted; with nothing selected it ends the page's main content.
  const pasteTarget = () => {
    const el = selected()
    if (el && el.localName === "img") { return { replace: el } }
    if (el && el !== doc.body && el.parentElement) {
      return { insert: { parent: el.parentElement, index: siblings(el.parentElement).indexOf(el) + 1 } }
    }
    const parent = main()
    return { insert: { parent, index: siblings(parent).length } }
  }

  const paste = (event) => {
    if (editing()) { return }
    const files = filesOf(event.clipboardData)
    if (files.length === 0) { return }
    event.preventDefault()
    event.stopImmediatePropagation()
    onFiles(files, pasteTarget())
  }

  const listeners = [
    ["dragenter", over],
    ["dragover", over],
    ["dragleave", leave],
    ["drop", dropped],
    ["paste", paste]
  ]

  return {
    attach() { for (const [type, fn] of listeners) { view.addEventListener(type, fn, true) } },
    detach() {
      for (const [type, fn] of listeners) { view.removeEventListener(type, fn, true) }
      hide()
    },
    targetAt,
    pasteTarget
  }
}
