// Editing an element's text in place. Every input is intercepted and applied
// to a character model, and the element's content is rebuilt from it, so only
// text, line breaks, locked parts and the allowlisted formats ever enter.
import { read, write, normalize } from "../segments.js"
import * as units from "../units.js"

const KEYS = { b: "strong", i: "em", u: "u", e: "code", k: "a" }

export const FORMATS = [
  ["strong", "Bold"], ["em", "Italic"], ["u", "Underline"], ["s", "Strikethrough"], ["code", "Code"], ["a", "Link"], ["clear", "Clear formatting"]
]

const LEAVES = new Set(["img", "input", "textarea", "select", "video", "audio", "iframe", "canvas", "svg", "br", "hr", "embed", "object", "picture", "script", "style", "template"])
const INLINE = new Set([
  "strong", "em", "b", "i", "u", "s", "strike", "del", "ins", "code", "kbd", "samp", "var", "a", "br", "span", "small",
  "mark", "sup", "sub", "abbr", "cite", "q", "dfn", "time", "data", "bdi", "bdo", "label", "font"
])

const locked = (el) => el.hasAttribute("data-locked")

const flattens = (el) =>
  Array.from(el.children).every((child) => locked(child) ||
    (INLINE.has(child.localName) && flattens(child)))

// Whether `el` holds text that editing can rebuild without losing any markup:
// every element inside it is an inline one (kept whole, attributes and all)
// or a locked part.
export const bearsText = (el) =>
  !LEAVES.has(el.localName) && (el.textContent || "").trim() !== "" && flattens(el)

// Whether `el` has text of its own beside its inline children, so a press on
// one of them means the sentence they sit in.
export const mixed = (el) =>
  Array.from(el.childNodes).some((n) => n.nodeType === 3 && n.data.trim() !== "") && el.children.length > 0

export const inline = (el) => INLINE.has(el.localName)

const length = (node) => (node.nodeType === 3 ? node.data.length : 1)

export function createText({ doc, overlay, segments, onCommit, onEnd, ask }) {
  const view = doc.defaultView
  let session = null

  const atomic = (node) => node.nodeType === 1 && (node.localName === "br" || node.getAttribute("data-locked") !== null)

  // The character offset of a DOM position inside the edited element.
  const offsetOf = (container, offset) => {
    const r = doc.createRange()
    r.setStart(session.el, 0)
    r.setEnd(container, offset)
    return measure(r.cloneContents())
  }

  const measure = (node) => {
    if (!node) { return 0 }
    if (node.nodeType === 3 || (node.nodeType === 1 && atomic(node))) { return length(node) }
    return Array.from(node.childNodes).reduce((sum, child) => sum + measure(child), 0)
  }

  // The DOM position of a character offset.
  const positionOf = (target) => {
    let left = target
    let result = null
    const walk = (node) => {
      if (result) { return }
      if (node.nodeType === 3) {
        if (left <= node.data.length) { result = [node, left]; return }
        left -= node.data.length
        return
      }
      if (atomic(node)) {
        if (left === 0) { result = [node.parentNode, Array.prototype.indexOf.call(node.parentNode.childNodes, node)]; return }
        left -= 1
        if (left === 0) { result = [node.parentNode, Array.prototype.indexOf.call(node.parentNode.childNodes, node) + 1] }
        return
      }
      for (const child of Array.from(node.childNodes)) { walk(child) }
    }
    for (const child of Array.from(session.el.childNodes)) { walk(child) }
    return result || [session.el, session.el.childNodes.length]
  }

  const range = () => {
    const selection = doc.getSelection()
    if (!selection || !selection.rangeCount) { return null }
    const r = selection.getRangeAt(0)
    if (!session.el.contains(r.startContainer) || !session.el.contains(r.endContainer)) { return null }
    const a = offsetOf(r.startContainer, r.startOffset)
    const b = offsetOf(r.endContainer, r.endOffset)
    return { start: Math.min(a, b), end: Math.max(a, b) }
  }

  const place = (start, end = start) => {
    const selection = doc.getSelection()
    const r = doc.createRange()
    const [sn, so] = positionOf(start)
    const [en, eo] = positionOf(end)
    r.setStart(sn, so)
    r.setEnd(en, eo)
    selection.removeAllRanges()
    selection.addRange(r)
  }

  const model = () => units.fromSegments(read(session.el.childNodes))

  const render = (next, start, end = start) => {
    write(session.el, units.toSegments(next))
    place(start, end)
    bar()
  }

  const replace = (inserted) => {
    const sel = range() || { start: 0, end: 0 }
    const current = model()
    const next = units.insert(current, sel.start, sel.end, inserted)
    render(next, sel.start + inserted.length)
  }

  const removeAt = (backward, word) => {
    const sel = range() || { start: 0, end: 0 }
    const current = model()
    let { start, end } = sel
    if (start === end) {
      if (backward) {
        if (start === 0) { return }
        start -= 1
        if (word) { while (start > 0 && current[start - 1].ch && /\S/.test(current[start - 1].ch)) { start -= 1 } }
      } else {
        if (end >= current.length) { return }
        end += 1
        if (word) { while (end < current.length && current[end].ch && /\S/.test(current[end].ch)) { end += 1 } }
      }
    }
    render(units.insert(current, start, end, []), start)
  }

  // `ask(prompt, done)` answers with a link address, or null to back out.
  const format = (mark, after) => {
    const sel = range()
    const finish = () => { if (after) { after() } }
    if (!sel || sel.start === sel.end) { finish(); return }
    const current = model()
    if (mark === "clear") { render(units.clear(current, sel.start, sel.end), sel.start, sel.end); finish(); return }
    if (mark === "a" && !current.slice(sel.start, sel.end).every((u) => u.ch === undefined || u.marks.includes("a"))) {
      if (!ask) { finish(); return }
      ask("Link address", (href) => {
        if (!session) { return }
        session.el.focus()
        if (href) { render(units.toggle(model(), sel.start, sel.end, "a", href), sel.start, sel.end) } else { place(sel.start, sel.end) }
        finish()
      })
      return
    }
    render(units.toggle(current, sel.start, sel.end, mark), sel.start, sel.end)
    finish()
  }

  const pasted = (data) => {
    const html = data && data.getData("text/html")
    if (html) {
      const parsed = new view.DOMParser().parseFromString(html, "text/html")
      return units.fromSegments(read(parsed.body.childNodes, [], null, [], { wraps: false }))
    }
    const plain = (data && data.getData("text/plain")) || ""
    return units.typed(plain.replace(/\r\n?/g, "\n"), { marks: [], href: undefined })
  }

  const beforeinput = (event) => {
    if (!session) { return }
    event.preventDefault()
    const type = event.inputType
    const sel = range() || { start: 0, end: 0 }
    const current = model()
    switch (type) {
      case "insertText":
      case "insertReplacementText":
      case "insertCompositionText": {
        const text = event.data != null ? event.data : (event.dataTransfer && event.dataTransfer.getData("text/plain")) || ""
        replace(units.typed(text, units.marksAt(current, sel.start)))
        break
      }
      case "insertParagraph":
      case "insertLineBreak":
        replace([{ br: true }])
        break
      case "insertFromPaste":
      case "insertFromDrop":
      case "insertFromYank":
        replace(pasted(event.dataTransfer))
        break
      case "deleteContentBackward":
      case "deleteSoftLineBackward":
      case "deleteHardLineBackward":
        removeAt(true, false)
        break
      case "deleteWordBackward":
        removeAt(true, true)
        break
      case "deleteContentForward":
      case "deleteSoftLineForward":
      case "deleteHardLineForward":
        removeAt(false, false)
        break
      case "deleteWordForward":
        removeAt(false, true)
        break
      case "deleteByCut":
      case "deleteByDrag":
      case "deleteContent":
        render(units.insert(current, sel.start, sel.end, []), sel.start)
        break
      case "formatBold": format("strong"); break
      case "formatItalic": format("em"); break
      case "formatUnderline": format("u"); break
      case "formatStrikeThrough": format("s"); break
      case "formatRemove": format("clear"); break
      default:
        break
    }
  }

  const paste = (event) => {
    if (!session) { return }
    event.preventDefault()
    event.stopPropagation()
    replace(pasted(event.clipboardData))
  }

  const keydown = (event) => {
    if (!session) { return }
    event.stopPropagation()
    if (event.key === "Escape") {
      event.preventDefault()
      discard()
      return
    }
    const mod = event.metaKey || event.ctrlKey
    const mark = mod && !event.altKey && KEYS[event.key.toLowerCase()]
    if (mark) {
      event.preventDefault()
      format(mark)
    } else if (mod && event.key.toLowerCase() === "z") {
      event.preventDefault()
    } else if (event.key === "Enter") {
      event.preventDefault()
      replace([{ br: true }])
    }
  }

  const focusout = (event) => {
    if (!session) { return }
    if (event.relatedTarget && session.el.contains(event.relatedTarget)) { return }
    if (event.relatedTarget === overlay.host) { return }
    commit()
  }

  const bar = () => {
    if (!session) { overlay.formats(null); return }
    const sel = range()
    if (!sel || sel.start === sel.end) { overlay.formats(null); return }
    const r = doc.getSelection().getRangeAt(0).getBoundingClientRect()
    const current = model().slice(sel.start, sel.end).filter((u) => u.ch !== undefined)
    const active = FORMATS.map(([name]) => name).filter((name) => current.length && current.every((u) => u.marks.includes(name)))
    overlay.formats(r, active)
  }

  const selectionchange = () => { if (session) { bar() } }

  const end = () => {
    const { el, editable } = session
    el.removeEventListener("beforeinput", beforeinput, true)
    el.removeEventListener("paste", paste, true)
    el.removeEventListener("keydown", keydown, true)
    el.removeEventListener("focusout", focusout, true)
    doc.removeEventListener("selectionchange", selectionchange)
    if (editable === null) { el.removeAttribute("contenteditable") } else { el.setAttribute("contenteditable", editable) }
    overlay.formats(null)
    overlay.state("editing", null)
    session = null
    if (onEnd) { onEnd(el) }
  }

  const restore = () => {
    const { el, original } = session
    while (el.firstChild) { el.removeChild(el.firstChild) }
    for (const node of original) { el.appendChild(node) }
  }

  const discard = () => {
    if (!session) { return }
    restore()
    end()
  }

  const commit = () => {
    if (!session) { return }
    const { el, before } = session
    const after = normalize(read(el.childNodes))
    const changed = JSON.stringify(after) !== JSON.stringify(normalize(before))
    if (changed) { write(el, after) } else { restore() }
    end()
    if (changed) { onCommit(el, after, before) }
  }

  return {
    active: () => Boolean(session),
    element: () => (session ? session.el : null),
    format: (mark, after) => { if (session) { format(mark, after) } },
    selectAll: () => { if (session) { place(0, measure(session.el)); bar() } },

    start(el) {
      if (session) { commit() }
      const before = segments(el)
      const original = Array.from(el.childNodes).map((node) => node.cloneNode(true))
      session = { el, before, original, editable: el.getAttribute("contenteditable") }
      write(el, before)
      el.setAttribute("contenteditable", "true")
      el.addEventListener("beforeinput", beforeinput, true)
      el.addEventListener("paste", paste, true)
      el.addEventListener("keydown", keydown, true)
      el.addEventListener("focusout", focusout, true)
      doc.addEventListener("selectionchange", selectionchange)
      overlay.state("editing", "")
      el.focus()
      const total = measure(el)
      place(total)
    },

    commit,
    discard
  }
}
