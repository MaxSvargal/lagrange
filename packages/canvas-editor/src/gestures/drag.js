// Moving an element: reordered into the slot the drop resolver picks, or, when
// it is absolutely or fixed positioned, repositioned by its offsets.
import { resolveDrop } from "../drop.js"
import { px } from "../dom.js"

const THRESHOLD = 4
const SCROLL_ZONE = 32
const NEVER_CONTAINS = new Set(["img", "input", "textarea", "select", "video", "audio", "iframe", "canvas", "svg", "br", "hr", "embed", "object", "picture", "source", "track", "wbr", "area", "col", "meta", "link", "button"])
const INLINE_LEAVES = new Set(["span", "a", "strong", "em", "b", "i", "u", "s", "code", "small", "label", "sup", "sub", "mark"])

export function createDrag({ doc, overlay, address, editable, onMove, onOffset, onStart, onEnd }) {
  const view = doc.defaultView
  const origins = new WeakMap()
  let session = null

  const positioned = (el) => ["absolute", "fixed"].includes(view.getComputedStyle(el).position)

  const leaf = (el) =>
    NEVER_CONTAINS.has(el.localName) ||
    INLINE_LEAVES.has(el.localName) ||
    (el.children.length === 0 && (el.textContent || "").trim() !== "")

  const containerAt = (x, y) => {
    const { movers, homes } = session
    for (const el of doc.elementsFromPoint(x, y)) {
      if (el === overlay.host || movers.some((m) => m === el || m.contains(el))) { continue }
      if (el === doc.documentElement) { break }
      if (!editable(el) && el !== doc.body) { continue }
      if (leaf(el) && !homes.includes(el)) { continue }
      return el
    }
    return doc.body
  }

  const layout = (el) => {
    const cs = view.getComputedStyle(el)
    return { display: cs.display, direction: cs.flexDirection, wrap: cs.flexWrap, rtl: cs.direction === "rtl", flow: cs.gridAutoFlow }
  }

  const inset = (el, rect) => {
    const cs = view.getComputedStyle(el)
    const side = (name) => (parseFloat(cs[`padding${name}`]) || 0) + (parseFloat(cs[`border${name}Width`]) || 0)
    const left = rect.left + side("Left")
    const top = rect.top + side("Top")
    return { left, top, width: Math.max(0, rect.right - side("Right") - left), height: Math.max(0, rect.bottom - side("Bottom") - top) }
  }

  const siblings = (el, skip) => Array.from(el.children).filter((c) => !skip.includes(c) && c !== overlay.host)

  const geometry = (el, dragged, deep) => {
    const kids = siblings(el, dragged)
    const parentEl = el === doc.body ? null : el.parentElement
    const rect = el.getBoundingClientRect()
    return {
      el,
      rect,
      content: inset(el, rect),
      layout: layout(el),
      children: deep ? kids.map((c, index) => ({ el: c, index, rect: c.getBoundingClientRect(), positioned: positioned(c) })) : [],
      parent: deep && parentEl && (parentEl === doc.body || editable(parentEl)) ? geometry(parentEl, dragged, false) : null,
      index: parentEl ? siblings(parentEl, dragged).indexOf(el) : 0
    }
  }

  const autoscroll = () => {
    if (!session || !session.active) { return }
    const { x, y } = session.pointer
    const w = view.innerWidth
    const h = view.innerHeight
    const dy = y < SCROLL_ZONE ? -(SCROLL_ZONE - y) : y > h - SCROLL_ZONE ? y - (h - SCROLL_ZONE) : 0
    const dx = x < SCROLL_ZONE ? -(SCROLL_ZONE - x) : x > w - SCROLL_ZONE ? x - (w - SCROLL_ZONE) : 0
    if (dx || dy) {
      view.scrollBy(dx / 2, dy / 2)
      track()
    }
    session.scroll = view.requestAnimationFrame(autoscroll)
  }

  const track = () => {
    const { pointer, movers } = session
    if (session.offsets) {
      for (const each of session.offsets) {
        each.el.style.left = px(each.left + pointer.x - session.start.x)
        each.el.style.top = px(each.top + pointer.y - session.start.y)
      }
      return
    }
    const box = geometry(containerAt(pointer.x, pointer.y), movers, true)
    const slot = resolveDrop(pointer, box)
    const target = slot.box.el
    session.slot = { el: target, index: slot.index, axis: slot.axis, address: address(target) }
    overlay.drop(target.getBoundingClientRect(), slot.line, session.slot)
  }

  const finish = () => {
    if (!session) { return }
    view.removeEventListener("pointermove", move, true)
    view.removeEventListener("pointerup", up, true)
    view.removeEventListener("pointercancel", cancel, true)
    if (session.scroll) { view.cancelAnimationFrame(session.scroll) }
    try { session.el.releasePointerCapture(session.id) } catch (_gone) {}
    overlay.drop(null, null, null)
    overlay.state("dragging", null)
    const was = session
    session = null
    if (was.active && onEnd) { onEnd() }
  }

  const begin = () => {
    session.active = true
    overlay.state("dragging", address(session.el) ?? "")
    try { session.el.setPointerCapture(session.id) } catch (_gone) {}
    const free = positioned(session.el)
    session.movers = session.group.filter((m) => positioned(m) === free)
    if (free) {
      session.offsets = session.movers.map((m) => {
        const cs = view.getComputedStyle(m)
        return {
          el: m,
          left: parseFloat(cs.left) || 0,
          top: parseFloat(cs.top) || 0,
          before: { width: m.style.width, height: m.style.height, left: m.style.left, top: m.style.top }
        }
      })
    }
    if (onStart) { onStart(session.el) }
    session.scroll = view.requestAnimationFrame(autoscroll)
  }

  const move = (event) => {
    if (!session || event.pointerId !== session.id) { return }
    event.preventDefault()
    event.stopImmediatePropagation()
    session.pointer = { x: event.clientX, y: event.clientY }
    if (!session.active) {
      if (Math.hypot(event.clientX - session.start.x, event.clientY - session.start.y) < THRESHOLD) { return }
      begin()
    }
    track()
  }

  const up = (event) => {
    if (!session || event.pointerId !== session.id) { return }
    event.preventDefault()
    event.stopImmediatePropagation()
    const { active, slot, offsets, movers, onTap } = session
    if (!active && onTap) {
      finish()
      onTap()
      return
    }
    if (active && offsets) {
      const moved = offsets.map((each) => ({ el: each.el, position: { left: each.el.style.left, top: each.el.style.top }, before: each.before }))
      finish()
      onOffset(moved)
      return
    }
    finish()
    if (active && slot && slot.address != null) {
      for (const m of movers) { origins.set(m, m.parentElement) }
      onMove(movers, slot)
    }
  }

  const cancel = () => {
    if (!session) { return }
    for (const each of session.offsets || []) {
      each.el.style.left = each.before.left
      each.el.style.top = each.before.top
      if (each.el.getAttribute("style") === "") { each.el.removeAttribute("style") }
    }
    finish()
  }

  return {
    active: () => Boolean(session && session.active),

    arm(el, event, selection = [el], onTap = null) {
      if (session) { finish() }
      const group = selection.includes(el) ? selection.slice() : [el]
      group.sort((a, b) => (a === b ? 0 : a.compareDocumentPosition(b) & 4 ? -1 : 1))
      const homes = group.flatMap((m) => [m.parentElement, origins.get(m)]).filter(Boolean)
      session = {
        el,
        group,
        movers: group,
        homes,
        onTap,
        id: event.pointerId,
        start: { x: event.clientX, y: event.clientY },
        pointer: { x: event.clientX, y: event.clientY },
        active: false
      }
      view.addEventListener("pointermove", move, true)
      view.addEventListener("pointerup", up, true)
      view.addEventListener("pointercancel", cancel, true)
    },

    cancel
  }
}
