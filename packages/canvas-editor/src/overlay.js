// What the editor draws: hover and selection outlines, eight handles, the drop
// container and line, a label and a notice. Drawn in a top-layer popover with
// a closed shadow root, so the page's styles cannot reach it and nothing is
// written onto the page's own elements. The state is mirrored onto the host's
// `data-*` attributes.
import { FORMATS } from "./gestures/text.js"

const CSS = `
:host { all: initial; }
.layer { position: fixed; inset: 0; pointer-events: none; }
.box { position: fixed; box-sizing: border-box; pointer-events: none; display: none; }
.hover { outline: 1px dashed #3b82f6; outline-offset: -1px; }
.selection { outline: 2px solid #2563eb; outline-offset: -1px; }
.container { outline: 2px dashed #16a34a; outline-offset: -2px; background: rgba(22, 163, 74, 0.06); }
.line { background: #16a34a; border-radius: 2px; }
.label { position: fixed; display: none; font: 600 11px/16px system-ui, sans-serif; color: #fff;
  background: #2563eb; padding: 0 6px; border-radius: 3px; white-space: nowrap; pointer-events: none; }
.label.hovering { background: #3b82f6; opacity: 0.85; }
.handle { position: fixed; width: 8px; height: 8px; margin: -4px 0 0 -4px; box-sizing: border-box;
  background: #fff; border: 1.5px solid #2563eb; border-radius: 2px; pointer-events: auto; display: none; }
.formats { position: fixed; display: none; gap: 2px; padding: 3px; background: #111827; border-radius: 6px;
  pointer-events: auto; box-shadow: 0 2px 8px rgba(0,0,0,.25); }
.formats button { all: unset; font: 600 12px/20px system-ui, sans-serif; color: #e5e7eb; padding: 0 6px;
  border-radius: 4px; cursor: pointer; }
.formats button[aria-pressed="true"] { background: #2563eb; color: #fff; }
.notice { position: fixed; left: 50%; bottom: 16px; transform: translateX(-50%); display: none;
  font: 500 12px/18px system-ui, sans-serif; color: #fff; background: #111827; padding: 6px 10px;
  border-radius: 6px; max-width: 80vw; pointer-events: none; }
`

export const HANDLES = ["nw", "n", "ne", "e", "se", "s", "sw", "w"]

const CURSORS = { nw: "nwse-resize", se: "nwse-resize", ne: "nesw-resize", sw: "nesw-resize", n: "ns-resize", s: "ns-resize", e: "ew-resize", w: "ew-resize" }

export function createOverlay(doc, { onHandle } = {}) {
  const host = doc.createElement("div")
  host.setAttribute("data-canvas-editor", "")
  host.setAttribute("popover", "manual")
  host.style.cssText =
    "position:fixed;inset:0;width:auto;height:auto;margin:0;padding:0;border:0;background:transparent;overflow:visible;pointer-events:none;z-index:2147483647"
  const root = host.attachShadow({ mode: "closed" })
  const view = doc.defaultView

  if (view.CSSStyleSheet && "adoptedStyleSheets" in root) {
    const sheet = new view.CSSStyleSheet()
    sheet.replaceSync(CSS)
    root.adoptedStyleSheets = [sheet]
  } else {
    const style = doc.createElement("style")
    style.textContent = CSS
    root.appendChild(style)
  }

  const layer = doc.createElement("div")
  layer.className = "layer"
  root.appendChild(layer)

  const part = (className) => {
    const el = doc.createElement("div")
    el.className = className
    layer.appendChild(el)
    return el
  }

  const groupBoxes = []
  const hover = part("box hover")
  const hoverLabel = part("label hovering")
  const selection = part("box selection")
  const label = part("label")
  const container = part("box container")
  const line = part("box line")
  const notice = part("notice")
  const formatBar = part("formats")
  let formatHandler = null
  const formatButtons = FORMATS.map(([name, text]) => {
    const button = doc.createElement("button")
    button.type = "button"
    button.dataset.format = name
    button.textContent = text
    button.addEventListener("pointerdown", (event) => { event.preventDefault(); event.stopPropagation() })
    button.addEventListener("mousedown", (event) => { event.preventDefault(); event.stopPropagation() })
    button.addEventListener("click", (event) => {
      event.preventDefault()
      event.stopPropagation()
      if (formatHandler) { formatHandler(name) }
    })
    formatBar.appendChild(button)
    return button
  })
  const handles = HANDLES.map((name) => {
    const handle = part("handle")
    handle.dataset.handle = name
    handle.style.cursor = CURSORS[name]
    handle.addEventListener("pointerdown", (event) => onHandle && onHandle(name, event))
    return handle
  })

  const place = (el, rect) => {
    if (!rect) { el.style.display = "none"; return }
    el.style.display = "block"
    el.style.left = `${rect.left}px`
    el.style.top = `${rect.top}px`
    el.style.width = `${Math.max(rect.width, 0)}px`
    el.style.height = `${Math.max(rect.height, 0)}px`
  }

  const placeLabel = (el, rect, text) => {
    if (!rect || !text) { el.style.display = "none"; return }
    el.textContent = text
    el.style.display = "block"
    el.style.left = `${rect.left}px`
    el.style.top = `${rect.top >= 18 ? rect.top - 18 : rect.top + rect.height + 2}px`
  }

  const box = (rect) => (rect ? `${Math.round(rect.left)} ${Math.round(rect.top)} ${Math.round(rect.width)} ${Math.round(rect.height)}` : null)

  const mirror = (name, value) => {
    if (value === null || value === undefined || value === false) { host.removeAttribute(`data-${name}`) } else { host.setAttribute(`data-${name}`, value === true ? "" : String(value)) }
  }

  let noticeTimer = null

  return {
    host,

    mount() {
      if (!host.isConnected) { doc.documentElement.appendChild(host) }
      if (typeof host.showPopover === "function" && !host.matches(":popover-open")) {
        try { host.showPopover() } catch (_closed) {}
      }
    },

    unmount() {
      if (typeof host.hidePopover === "function") {
        try { host.hidePopover() } catch (_closed) {}
      }
      host.remove()
    },

    hover(rect, text, address) {
      place(hover, rect)
      placeLabel(hoverLabel, rect, text)
      mirror("hover", rect ? address ?? "" : null)
      mirror("hover-label", rect ? text : null)
      mirror("hover-box", box(rect))
    },

    select(rect, text, address, { resizable = true } = {}) {
      place(selection, rect)
      placeLabel(label, rect, text)
      mirror("selected", rect ? address ?? "" : null)
      mirror("selected-label", rect ? text : null)
      mirror("selected-box", box(rect))
      const points = rect && resizable ? {
        nw: [rect.left, rect.top], n: [rect.left + rect.width / 2, rect.top], ne: [rect.left + rect.width, rect.top],
        e: [rect.left + rect.width, rect.top + rect.height / 2], se: [rect.left + rect.width, rect.top + rect.height],
        s: [rect.left + rect.width / 2, rect.top + rect.height], sw: [rect.left, rect.top + rect.height],
        w: [rect.left, rect.top + rect.height / 2]
      } : null
      handles.forEach((handle, i) => {
        if (!points) { handle.style.display = "none"; return }
        const [x, y] = points[HANDLES[i]]
        handle.style.display = "block"
        handle.style.left = `${x}px`
        handle.style.top = `${y}px`
      })
      mirror("handles", points ? HANDLES.length : null)
    },

    group(rects) {
      while (groupBoxes.length < rects.length) { groupBoxes.push(part("box selection")) }
      groupBoxes.forEach((el, i) => place(el, rects[i] || null))
      mirror("group", rects.length > 0 ? rects.length : null)
    },

    drop(rect, lineRect, slot) {
      place(container, rect)
      place(line, lineRect && {
        left: Math.min(lineRect.x1, lineRect.x2) - (lineRect.x1 === lineRect.x2 ? 1 : 0),
        top: Math.min(lineRect.y1, lineRect.y2) - (lineRect.y1 === lineRect.y2 ? 1 : 0),
        width: Math.abs(lineRect.x2 - lineRect.x1) || 2,
        height: Math.abs(lineRect.y2 - lineRect.y1) || 2
      })
      mirror("drop-container", slot ? slot.address ?? "" : null)
      mirror("drop-index", slot ? slot.index : null)
      mirror("drop-axis", slot ? slot.axis : null)
      mirror("drop-line", lineRect ? [lineRect.x1, lineRect.y1, lineRect.x2, lineRect.y2].map(Math.round).join(" ") : null)
      mirror("drop-box", box(rect))
    },

    state(name, value) { mirror(name, value) },

    onFormat(handler) { formatHandler = handler },

    formats(rect, active = []) {
      if (!rect) { formatBar.style.display = "none"; mirror("formats", null); return }
      formatBar.style.display = "flex"
      formatBar.style.left = `${Math.max(4, rect.left)}px`
      formatBar.style.top = `${rect.top >= 34 ? rect.top - 32 : rect.top + rect.height + 6}px`
      formatButtons.forEach((button) => button.setAttribute("aria-pressed", String(active.includes(button.dataset.format))))
      mirror("formats", active.join(" "))
    },

    notice(text, { hold = false } = {}) {
      clearTimeout(noticeTimer)
      if (!text) { notice.style.display = "none"; mirror("notice", null); return }
      notice.textContent = text
      notice.style.display = "block"
      mirror("notice", text)
      if (!hold) { noticeTimer = setTimeout(() => { notice.style.display = "none"; mirror("notice", null) }, 4000) }
    }
  }
}
