// Resizing by one of the selection's eight handles: live while the pointer
// moves, one step when it is released.
import { px } from "../dom.js"

const sign = (handle) => ({
  x: handle.includes("e") ? 1 : handle.includes("w") ? -1 : 0,
  y: handle.includes("s") ? 1 : handle.startsWith("n") ? -1 : 0
})

// The sides a handle drag writes, from the start size and the pointer delta;
// a side the handle does not move is left out. With `keep`, the other side
// follows at the start ratio, a corner by the scale further from 1.
export function fit({ handle, width, height, dx, dy, keep = false }) {
  const { x, y } = sign(handle)
  const w = x ? Math.max(1, width + x * dx) : undefined
  const h = y ? Math.max(1, height + y * dy) : undefined
  if (!keep || width <= 0 || height <= 0) { return { width: w, height: h } }
  if (x && y) {
    const sx = w / width
    const sy = h / height
    const scale = Math.max(Math.abs(sx - 1) >= Math.abs(sy - 1) ? sx : sy, 1 / width, 1 / height)
    return { width: width * scale, height: height * scale }
  }
  if (x) { return { width: w, height: Math.max(1, (w * height) / width) } }
  return { width: Math.max(1, (h * width) / height), height: h }
}

export function createResize({ doc, overlay, selected, onResize, onStart, onEnd }) {
  const view = doc.defaultView
  let session = null

  const move = (event) => {
    if (!session || event.pointerId !== session.id) { return }
    event.preventDefault()
    event.stopImmediatePropagation()
    const { el, handle, start, width, height, before } = session
    const next = fit({ handle, width, height, dx: event.clientX - start.x, dy: event.clientY - start.y, keep: event.shiftKey })
    session.touched = []
    for (const side of ["width", "height"]) {
      if (next[side] === undefined) {
        el.style[side] = before[side]
      } else {
        el.style[side] = px(next[side])
        session.touched.push(side)
      }
    }
    session.moved = true
  }

  const stop = () => {
    view.removeEventListener("pointermove", move, true)
    view.removeEventListener("pointerup", up, true)
    view.removeEventListener("pointercancel", cancel, true)
    overlay.state("resizing", null)
    session = null
    if (onEnd) { onEnd() }
  }

  const up = (event) => {
    if (!session || event.pointerId !== session.id) { return }
    event.preventDefault()
    event.stopImmediatePropagation()
    const { el, before, moved, touched } = session
    const size = {}
    for (const side of touched) { size[side] = el.style[side] }
    stop()
    if (moved) { onResize(el, size, before) }
  }

  const cancel = () => {
    if (!session) { return }
    const { el, before } = session
    el.style.width = before.width
    el.style.height = before.height
    if (el.getAttribute("style") === "") { el.removeAttribute("style") }
    stop()
  }

  return {
    active: () => Boolean(session),

    start(handle, event) {
      const el = selected()
      if (!el) { return }
      event.preventDefault()
      event.stopPropagation()
      const cs = view.getComputedStyle(el)
      session = {
        el,
        handle,
        id: event.pointerId,
        start: { x: event.clientX, y: event.clientY },
        width: parseFloat(cs.width) || el.getBoundingClientRect().width,
        height: parseFloat(cs.height) || el.getBoundingClientRect().height,
        before: { width: el.style.width, height: el.style.height, left: el.style.left, top: el.style.top },
        moved: false,
        touched: []
      }
      try { event.target.setPointerCapture(event.pointerId) } catch (_gone) {}
      overlay.state("resizing", handle)
      if (onStart) { onStart(el) }
      view.addEventListener("pointermove", move, true)
      view.addEventListener("pointerup", up, true)
      view.addEventListener("pointercancel", cancel, true)
    },

    cancel
  }
}
