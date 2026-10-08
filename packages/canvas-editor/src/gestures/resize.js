// Resizing by one of the selection's eight handles: live while the pointer
// moves, one step when it is released.
import { px } from "../dom.js"

export function createResize({ doc, overlay, selected, onResize, onStart, onEnd }) {
  const view = doc.defaultView
  let session = null

  const move = (event) => {
    if (!session || event.pointerId !== session.id) { return }
    event.preventDefault()
    event.stopImmediatePropagation()
    const { el, handle, start, width, height } = session
    const dx = event.clientX - start.x
    const dy = event.clientY - start.y
    if (handle.includes("e")) { el.style.width = px(Math.max(1, width + dx)) }
    if (handle.includes("w")) { el.style.width = px(Math.max(1, width - dx)) }
    if (handle.includes("s")) { el.style.height = px(Math.max(1, height + dy)) }
    if (handle.startsWith("n")) { el.style.height = px(Math.max(1, height - dy)) }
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
    const { el, before, moved, handle } = session
    const size = {}
    if (/[ew]/.test(handle)) { size.width = el.style.width }
    if (/[ns]/.test(handle)) { size.height = el.style.height }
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
        moved: false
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
