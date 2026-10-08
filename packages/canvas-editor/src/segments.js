// An element's inline content as segments: `{text, marks?, href?}`, `{br:
// true}`, or `{locked, label}` for a part that is moved and deleted whole but
// never typed into. Only the allowlisted inline formats survive.

export const MARKS = ["strong", "em", "u", "s", "code", "a"]

const ALIASES = { b: "strong", i: "em", strike: "s", del: "s" }

const markOf = (name) => {
  const lower = String(name).toLowerCase()
  return ALIASES[lower] || (MARKS.includes(lower) ? lower : null)
}

const safeHref = (href) => {
  const value = String(href || "").trim()
  return /^(https?:|mailto:|tel:|\/|#)/i.test(value) || !/^[a-z][a-z0-9+.-]*:/i.test(value) ? value : ""
}

// Segments from a node list (DOM or anything shaped like it).
export function read(nodes, marks = [], href = null, out = []) {
  for (const node of Array.from(nodes || [])) {
    if (node.nodeType === 3) {
      push(out, { text: node.data, marks, href })
    } else if (node.nodeType === 1) {
      const name = node.localName
      if (node.getAttribute && node.getAttribute("data-locked") !== null) {
        out.push({ locked: node.getAttribute("data-locked"), label: node.textContent || "" })
      } else if (name === "br") {
        out.push({ br: true })
      } else {
        const mark = markOf(name)
        const nextMarks = mark && !marks.includes(mark) ? [...marks, mark] : marks
        const nextHref = mark === "a" ? safeHref(node.getAttribute("href")) : href
        read(node.childNodes, nextMarks, nextHref, out)
        if (BLOCKS.has(name) && out.length && !out[out.length - 1].br) { out.push({ br: true }) }
      }
    }
  }
  return normalize(out)
}

const BLOCKS = new Set(["p", "div", "h1", "h2", "h3", "h4", "h5", "h6", "li", "ul", "ol", "blockquote", "pre", "section", "article", "header", "footer", "tr"])

const sameMarks = (a, b) =>
  (a.marks || []).length === (b.marks || []).length &&
  (a.marks || []).every((m, i) => b.marks[i] === m) && (a.href || null) === (b.href || null)

const push = (out, segment) => {
  if (segment.text === "") { return }
  const clean = { text: segment.text }
  if (segment.marks && segment.marks.length) { clean.marks = segment.marks.slice() }
  if (segment.marks && segment.marks.includes("a")) { clean.href = segment.href || "" }
  out.push(clean)
}

// Adjacent text with the same marks merged, trailing line breaks dropped.
export function normalize(segments) {
  const out = []
  for (const segment of segments) {
    const last = out[out.length - 1]
    if (segment.text !== undefined && last && last.text !== undefined && sameMarks(last, segment)) {
      last.text += segment.text
    } else if (segment.text === undefined || segment.text !== "") {
      out.push({ ...segment, ...(segment.marks ? { marks: segment.marks.slice() } : {}) })
    }
  }
  while (out.length && out[out.length - 1].br) { out.pop() }
  return out
}

// Builds `segments` as child nodes of `el`, replacing what was there.
export function write(el, segments) {
  const doc = el.ownerDocument
  while (el.firstChild) { el.removeChild(el.firstChild) }
  for (const segment of segments) {
    if (segment.br) {
      el.appendChild(doc.createElement("br"))
    } else if (segment.locked !== undefined) {
      const chip = doc.createElement("span")
      chip.setAttribute("data-locked", segment.locked)
      chip.setAttribute("contenteditable", "false")
      chip.textContent = segment.label
      el.appendChild(chip)
    } else {
      let node = doc.createTextNode(segment.text)
      for (const mark of (segment.marks || []).slice().reverse()) {
        const wrap = doc.createElement(mark)
        if (mark === "a") { wrap.setAttribute("href", segment.href || "") }
        wrap.appendChild(node)
        node = wrap
      }
      el.appendChild(node)
    }
  }
}

const escape = (text) =>
  String(text).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;")

// The allowlisted markup for `segments`. A locked part is written as its source.
export function toHtml(segments) {
  return segments.map((segment) => {
    if (segment.br) { return "<br>" }
    if (segment.locked !== undefined) { return segment.locked }
    let html = escape(segment.text)
    for (const mark of (segment.marks || []).slice().reverse()) {
      html = mark === "a" ? `<a href="${escape(segment.href || "")}">${html}</a>` : `<${mark}>${html}</${mark}>`
    }
    return html
  }).join("")
}

export const text = (segments) =>
  segments.map((s) => (s.br ? "\n" : s.locked !== undefined ? s.label : s.text)).join("")
