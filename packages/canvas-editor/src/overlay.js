// What the editor draws: hover and selection outlines, eight handles, the drop
// container and line, a label, the selection's toolbar and a notice. Drawn in a
// top-layer popover with
// a closed shadow root, so the page's styles cannot reach it and nothing is
// written onto the page's own elements. The state is mirrored onto the host's
// `data-*` attributes.
import { FORMATS } from "./gestures/text.js"

const ICONS = {
  edit: '<path d="M21.174 6.812a1 1 0 0 0-3.986-3.987L3.842 16.174a2 2 0 0 0-.5.83l-1.321 4.352a.5.5 0 0 0 .623.622l4.353-1.32a2 2 0 0 0 .83-.497z"/><path d="m15 5 4 4"/>',
  done: '<path d="M20 6 9 17l-5-5"/>',
  strong: '<path d="M6 12h9a4 4 0 0 1 0 8H7a1 1 0 0 1-1-1V5a1 1 0 0 1 1-1h7a4 4 0 0 1 0 8"/>',
  em: '<line x1="19" x2="10" y1="4" y2="4"/><line x1="14" x2="5" y1="20" y2="20"/><line x1="15" x2="9" y1="4" y2="20"/>',
  u: '<path d="M6 4v6a6 6 0 0 0 12 0V4"/><line x1="4" x2="20" y1="20" y2="20"/>',
  s: '<path d="M16 4H9a3 3 0 0 0-2.83 4"/><path d="M14 12a4 4 0 0 1 0 8H6"/><line x1="4" x2="20" y1="12" y2="12"/>',
  code: '<polyline points="16 18 22 12 16 6"/><polyline points="8 6 2 12 8 18"/>',
  a: '<path d="M10 13a5 5 0 0 0 7.54.54l3-3a5 5 0 0 0-7.07-7.07l-1.72 1.71"/><path d="M14 11a5 5 0 0 0-7.54-.54l-3 3a5 5 0 0 0 7.07 7.07l1.71-1.71"/>',
  clear: '<path d="M4 7V4h16v3"/><path d="M5 20h6"/><path d="M13 4 8 20"/><path d="m15 15 5 5"/><path d="m20 15-5 5"/>',
  parent: '<path d="M7 17V7h10"/><path d="M17 17 7 7"/>',
  duplicate: '<rect width="14" height="14" x="8" y="8" rx="2" ry="2"/><path d="M4 16c-1.1 0-2-.9-2-2V4c0-1.1.9-2 2-2h10c1.1 0 2 .9 2 2"/>',
  remove: '<path d="M3 6h18"/><path d="M19 6v14c0 1-1 2-2 2H7c-1 0-2-1-2-2V6"/><path d="M8 6V4c0-1 1-2 2-2h4c1 0 2 1 2 2"/><line x1="10" x2="10" y1="11" y2="17"/><line x1="14" x2="14" y1="11" y2="17"/>'
}

const SVG = "http://www.w3.org/2000/svg"

function icon(doc, name) {
  const svg = doc.createElementNS(SVG, "svg")
  svg.setAttribute("viewBox", "0 0 24 24")
  svg.setAttribute("aria-hidden", "true")
  for (const [, tag, attrs] of ICONS[name].matchAll(/<(\w+)([^>]*)\/>/g)) {
    const shape = doc.createElementNS(SVG, tag)
    for (const [, key, value] of attrs.matchAll(/([\w-]+)="([^"]*)"/g)) { shape.setAttribute(key, value) }
    svg.appendChild(shape)
  }
  return svg
}

const KEYS = { strong: "⌘B", em: "⌘I", u: "⌘U", code: "⌘E", a: "⌘K" }

// The toolbar, left to right: the tag, the text's own edit, its formats, then
// what is done to the element itself.
const ACTIONS = [
  ["edit", "Edit text", true], ["done", "Done", true], "|",
  ...FORMATS.map(([name, text]) => [name, text, false]), "|",
  ["parent", "Select parent", false], ["duplicate", "Duplicate", false], ["remove", "Delete", false]
]

const BAR_HEIGHT = 40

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
.bar { position: fixed; display: none; align-items: center; gap: 2px; padding: 4px; box-sizing: border-box;
  height: 40px; max-width: calc(100vw - 8px); overflow-x: auto; scrollbar-width: none;
  background: #fff; color: #37352f; border-radius: 8px; pointer-events: auto; white-space: nowrap;
  font: 500 13px/20px system-ui, sans-serif;
  box-shadow: 0 0 0 1px rgba(15,15,15,.06), 0 3px 6px rgba(15,15,15,.1), 0 9px 24px rgba(15,15,15,.18); }
.bar button { all: unset; display: inline-flex; align-items: center; justify-content: center; gap: 6px;
  box-sizing: border-box; height: 32px; min-width: 32px; padding: 0 8px; border-radius: 6px; cursor: pointer;
  color: inherit; font: inherit; }
.bar button:hover { background: rgba(55,53,47,.08); }
.bar button:active { background: rgba(55,53,47,.16); }
.bar button:focus-visible { outline: 2px solid #2383e2; outline-offset: -2px; }
.bar button[aria-pressed="true"] { color: #2383e2; background: rgba(35,131,226,.12); }
.bar button[disabled] { opacity: .35; cursor: default; background: none; }
.bar [hidden] { display: none !important; }
.bar svg { width: 18px; height: 18px; fill: none; stroke: currentColor; stroke-width: 2;
  stroke-linecap: round; stroke-linejoin: round; flex: none; }
.bar .sep { width: 1px; height: 20px; margin: 0 4px; background: rgba(55,53,47,.16); flex: none; }
.bar .tag { padding: 0 8px; color: rgba(55,53,47,.65); font: 500 12px/20px ui-monospace, SFMono-Regular, Menlo, monospace; }
.bar .danger:hover { color: #eb5757; background: rgba(235,87,87,.1); }
.bar form { display: flex; align-items: center; gap: 4px; margin: 0; }
.bar input { all: unset; box-sizing: border-box; height: 32px; width: 240px; padding: 0 8px; border-radius: 6px;
  background: rgba(55,53,47,.06); color: inherit; font: 400 13px/20px system-ui, sans-serif; }
.bar input:focus { outline: 2px solid #2383e2; outline-offset: -2px; }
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
  const bar = part("bar")
  bar.setAttribute("role", "toolbar")
  bar.setAttribute("aria-label", "Element")
  const tag = doc.createElement("span")
  tag.className = "tag"
  bar.appendChild(tag)
  const tools = doc.createElement("span")
  tools.style.cssText = "display:contents"
  bar.appendChild(tools)
  const linkForm = doc.createElement("form")
  linkForm.hidden = true
  const linkInput = doc.createElement("input")
  linkInput.type = "url"
  linkInput.placeholder = "Paste or type a link"
  linkInput.setAttribute("aria-label", "Link address")
  linkForm.appendChild(linkInput)
  bar.appendChild(linkForm)
  let actionHandler = null
  let linkDone = null
  const keep = (event) => { if (event.target !== linkInput) { event.preventDefault() } event.stopPropagation() }
  bar.addEventListener("pointerdown", keep)
  bar.addEventListener("mousedown", keep)
  const separators = []
  const buttons = new Map()
  for (const action of ACTIONS) {
    if (action === "|") {
      const sep = doc.createElement("span")
      sep.className = "sep"
      tools.appendChild(sep)
      separators.push(sep)
      continue
    }
    const [name, text, labelled] = action
    const button = doc.createElement("button")
    button.type = "button"
    button.dataset.action = name
    if (FORMATS.some(([format]) => format === name)) { button.dataset.format = name }
    if (name === "remove") { button.className = "danger" }
    button.setAttribute("aria-label", text)
    button.title = KEYS[name] ? `${text} ${KEYS[name]}` : text
    button.appendChild(icon(doc, name))
    if (labelled) {
      const label = doc.createElement("span")
      label.textContent = text
      button.appendChild(label)
    }
    button.addEventListener("click", (event) => {
      event.preventDefault()
      event.stopPropagation()
      if (actionHandler && !button.disabled) { actionHandler(name) }
    })
    tools.appendChild(button)
    buttons.set(name, button)
  }
  const closeLink = (value) => {
    const done = linkDone
    linkDone = null
    linkForm.hidden = true
    tools.hidden = false
    tag.hidden = false
    if (done) { done(value) }
  }
  linkForm.addEventListener("submit", (event) => {
    event.preventDefault()
    event.stopPropagation()
    closeLink(linkInput.value.trim() || null)
  })
  linkInput.addEventListener("keydown", (event) => {
    event.stopPropagation()
    if (event.key === "Escape") { event.preventDefault(); closeLink(null) }
  })
  linkInput.addEventListener("blur", () => { if (linkDone) { closeLink(null) } })
  let toolbarState = null
  let textRect = null
  let textActive = []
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

  const placeLabel = (el, rect, text, hidden = false) => {
    if (!rect || !text || hidden) { el.style.display = "none"; return }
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

  const drawBar = () => {
    if (!toolbarState) {
      bar.style.display = "none"
      mirror("toolbar", null)
      mirror("formats", null)
      return
    }
    const { rect, label: name, editing, can } = toolbarState
    tag.textContent = name || ""
    const show = (key, on) => { const b = buttons.get(key); if (b) { b.hidden = !on } }
    show("edit", can.text && !editing)
    show("done", editing)
    for (const [format] of FORMATS) {
      show(format, can.text || editing)
      buttons.get(format).setAttribute("aria-pressed", String(editing && textActive.includes(format)))
    }
    show("parent", can.parent && !editing)
    show("duplicate", can.duplicate && !editing)
    show("remove", can.remove && !editing)
    separators[0].hidden = !(can.text || editing)
    separators[1].hidden = editing || !(can.parent || can.duplicate || can.remove) || !(can.text || editing)
    bar.style.display = "flex"
    const anchor = editing && textRect ? textRect : rect
    const width = bar.offsetWidth || 0
    const viewWidth = view.innerWidth || doc.documentElement.clientWidth || 0
    const viewHeight = view.innerHeight || doc.documentElement.clientHeight || 0
    const above = anchor.top - BAR_HEIGHT - 8
    const below = anchor.top + anchor.height + 8
    const top = above >= 4 ? above : below + BAR_HEIGHT <= viewHeight - 4 ? below : Math.max(4, anchor.top + 4)
    bar.style.left = `${Math.max(4, Math.min(anchor.left, viewWidth - width - 4))}px`
    bar.style.top = `${top}px`
    mirror("toolbar", editing ? "text" : "element")
    mirror("formats", editing && textRect ? textActive.join(" ") : null)
  }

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
      placeLabel(label, rect, text, Boolean(rect && toolbarState))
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

    onAction(handler) { actionHandler = handler },

    // `state` is `{rect, label, editing, can: {text, parent, duplicate,
    // remove}}`, or null to put the toolbar away.
    toolbar(state) {
      toolbarState = state
      if (!state) { textRect = null; textActive = []; if (linkDone) { closeLink(null) } }
      drawBar()
    },

    formats(rect, active = []) {
      textRect = rect
      textActive = active
      drawBar()
    },

    // Asks for a link address in the toolbar itself; `done` gets the address,
    // or null when the person backs out.
    link(done, value = "") {
      if (linkDone) { closeLink(null) }
      linkDone = done
      linkInput.value = value
      tools.hidden = true
      tag.hidden = true
      linkForm.hidden = false
      linkInput.focus()
      linkInput.select()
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
