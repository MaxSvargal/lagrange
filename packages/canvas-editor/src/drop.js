// Where a dragged element lands, from geometry alone.
//
// A box is `{rect: {left, top, width, height}, content, layout, children,
// parent, index}`: `content` is the rect inside padding and border (the rect
// when absent), `layout` is `{display, direction, wrap, rtl, flow}` as computed
// styles report them, `children` are the candidate siblings (the dragged
// element left out) as `{rect, index, positioned, inline}`, `parent` is the
// enclosing box or null, and `index` is this box's own element index there.
//
// Returns `{box, index, line, axis}`: the box to insert into, the element
// index the dragged element takes there, and the line to draw, as
// `{x1, y1, x2, y2}`.

export const EDGE = 8

const right = (r) => r.left + r.width
const bottom = (r) => r.top + r.height
const midX = (r) => r.left + r.width / 2
const midY = (r) => r.top + r.height / 2

const near = (pointer, rect, edge) =>
  pointer.x - rect.left < edge || right(rect) - pointer.x < edge ||
  pointer.y - rect.top < edge || bottom(rect) - pointer.y < edge

const over = (pointer, rect) =>
  pointer.x >= rect.left && pointer.x <= right(rect) && pointer.y >= rect.top && pointer.y <= bottom(rect)

const kind = (layout = {}) => {
  const display = String(layout.display || "block")
  if (display.includes("flex")) { return "flex" }
  if (display.includes("grid")) { return "grid" }
  if (display.startsWith("inline")) { return "inline" }
  return "block"
}

// The flex main axis, and whether its visual order runs against the DOM order.
const flexAxis = (layout) => {
  const direction = String(layout.direction || "row")
  const horizontal = direction.startsWith("row")
  const reversed = direction.endsWith("-reverse") !== Boolean(horizontal && layout.rtl)
  return { horizontal, reversed }
}

const lineBetween = (box, horizontal, at) => {
  const r = box.content || box.rect
  return horizontal
    ? { x1: at, y1: r.top, x2: at, y2: bottom(r) }
    : { x1: r.left, y1: at, x2: right(r), y2: at }
}

// Children grouped into lines by their cross-axis extent, in visual order.
const lines = (children, horizontal) => {
  const start = (c) => (horizontal ? c.rect.top : c.rect.left)
  const end = (c) => (horizontal ? bottom(c.rect) : right(c.rect))
  const sorted = children.slice().sort((a, b) => start(a) - start(b))
  const out = []
  for (const child of sorted) {
    const last = out[out.length - 1]
    if (last && start(child) < last.end) {
      last.items.push(child)
      last.end = Math.max(last.end, end(child))
    } else {
      out.push({ start: start(child), end: end(child), items: [child] })
    }
  }
  for (const line of out) { line.items.sort((a, b) => a.index - b.index) }
  return out
}

const along = (box, pointer, children, horizontal, reversed) => {
  const main = horizontal ? pointer.x : pointer.y
  const mid = horizontal ? midX : midY
  const past = (c) => (reversed ? mid(c.rect) < main : mid(c.rect) > main)
  const ordered = children.slice().sort((a, b) => a.index - b.index)
  const next = ordered.find(past)

  if (next) {
    const edge = horizontal
      ? (reversed ? right(next.rect) : next.rect.left)
      : (reversed ? bottom(next.rect) : next.rect.top)
    return { index: next.index, at: edge }
  }

  const last = ordered[ordered.length - 1]
  if (!last) {
    const r = box.content || box.rect
    const start = horizontal ? (reversed ? right(r) : r.left) : (reversed ? bottom(r) : r.top)
    return { index: 0, at: start }
  }
  const edge = horizontal
    ? (reversed ? last.rect.left : right(last.rect))
    : (reversed ? last.rect.top : bottom(last.rect))
  return { index: last.index + 1, at: edge }
}

const flex = (box, pointer, children) => {
  const { horizontal, reversed } = flexAxis(box.layout)
  const wrapped = String(box.layout.wrap || "nowrap") !== "nowrap" && children.length > 1
  let pool = children

  if (wrapped) {
    const rows = lines(children, horizontal)
    const cross = horizontal ? pointer.y : pointer.x
    const line = rows.find((l) => cross < l.end) || rows[rows.length - 1]
    pool = line.items
    const { index, at } = along(box, pointer, pool, horizontal, reversed)
    const span = horizontal
      ? { x1: at, y1: line.start, x2: at, y2: line.end }
      : { x1: line.start, y1: at, x2: line.end, y2: at }
    return { index, line: span, axis: horizontal ? "x" : "y" }
  }

  const { index, at } = along(box, pointer, pool, horizontal, reversed)
  return { index, line: lineBetween(box, horizontal, at), axis: horizontal ? "x" : "y" }
}

const grid = (box, pointer, children) => {
  if (!children.length) { return { index: 0, line: lineBetween(box, false, box.rect.top), axis: "y" } }
  const distance = (c) => Math.hypot(midX(c.rect) - pointer.x, midY(c.rect) - pointer.y)
  const cell = children.reduce((best, c) => (distance(c) < distance(best) ? c : best))
  const byColumn = String(box.layout.flow || "row").startsWith("column")
  const after = byColumn ? pointer.y > midY(cell.rect) : (box.layout.rtl ? pointer.x < midX(cell.rect) : pointer.x > midX(cell.rect))

  if (byColumn) {
    const at = after ? bottom(cell.rect) : cell.rect.top
    return { index: cell.index + (after ? 1 : 0), line: { x1: cell.rect.left, y1: at, x2: right(cell.rect), y2: at }, axis: "y" }
  }
  const leading = box.layout.rtl ? !after : after
  const at = leading ? right(cell.rect) : cell.rect.left
  return { index: cell.index + (after ? 1 : 0), line: { x1: at, y1: cell.rect.top, x2: at, y2: bottom(cell.rect) }, axis: "x" }
}

const block = (box, pointer, children) => {
  const { index, at } = along(box, pointer, children, false, false)
  return { index, line: lineBetween(box, false, at), axis: "y" }
}

const inline = (box, pointer, children) => {
  if (!children.length) { return block(box, pointer, children) }
  const rows = lines(children, true)
  const line = rows.find((l) => pointer.y < l.end) || rows[rows.length - 1]
  const { index, at } = along(box, pointer, line.items, true, Boolean(box.layout.rtl))
  return { index, line: { x1: at, y1: line.start, x2: at, y2: line.end }, axis: "x" }
}

const beside = (box, pointer, edge) => {
  const parent = box.parent
  const kindOf = kind(parent.layout)
  const horizontal = kindOf === "flex" ? flexAxis(parent.layout).horizontal : kindOf === "inline"
  const r = box.rect
  const after = horizontal ? pointer.x > midX(r) : pointer.y > midY(r)
  const at = horizontal ? (after ? right(r) : r.left) : (after ? bottom(r) : r.top)
  const line = horizontal
    ? { x1: at, y1: r.top, x2: at, y2: bottom(r) }
    : { x1: r.left, y1: at, x2: right(r), y2: at }
  return { box: parent, index: box.index + (after ? 1 : 0), line, axis: horizontal ? "x" : "y", edge }
}

// The edge zone is the container's own margin of `edge` pixels: a point over
// a child flush with that edge is aimed at the child's slot.
export function resolveDrop(pointer, box, { edge = EDGE } = {}) {
  const children = (box.children || []).filter((c) => !c.positioned)
  if (box.parent && near(pointer, box.rect, edge) && !children.some((c) => over(pointer, c.rect))) {
    return beside(box, pointer, true)
  }

  const layout = box.layout || {}
  const resolve = { flex, grid, inline, block }[kind(layout)]
  const slot = resolve({ ...box, layout }, pointer, children)
  return { box, ...slot, edge: false }
}

// Where a dropped file goes: over an image it replaces it (`{replace: true,
// box}`), elsewhere it is inserted before or after the element under the
// pointer within that element's parent, whichever side is nearer. `box` is the
// element under the pointer, with `image` set when it is one; a box with no
// parent is the page, where the file goes into the flow.
export function resolveFileDrop(pointer, box) {
  if (box.image) { return { replace: true, box } }
  if (!box.parent) { return resolveDrop(pointer, box, { edge: 0 }) }
  return beside(box, pointer, false)
}
