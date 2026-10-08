// Operations the editor performs, their inverses, and how each is applied to a
// tree through a host. A host is the only thing that touches nodes:
//
//   resolve(address) -> node | null
//   rendered(address) -> node[]         optional: every node the address renders
//   address(node) -> string | null
//   parent(node) -> node | null
//   elements(node) -> node[]            element children, in order
//   insert(parent, node, index)         index counts element children
//   detach(node)
//   clone(node) -> node
//   size(node) -> {width, height, left, top}   values as strings, "" when unset
//   resize(node, {width, height, left, top})
//   content(node) -> segment[]
//   setContent(node, segment[])
//   style(node, property) -> string
//   setStyle(node, property, value)
//   attribute(node, name) -> string | null
//   setAttribute(node, name, value)       null removes it
//   create(parent, tag, attributes) -> node   a new element, not yet inserted
//
// An op is plain data, so it can be compared, sent and recorded.

export const move = (address, to, index) => ({ kind: "move", address, to, index })
export const SIZE = ["width", "height", "left", "top"]

export const resize = (address, size) => ({ kind: "resize", address, ...pick(size, SIZE) })
export const content = (address, segments) => ({ kind: "content", address, segments })
export const remove = (address) => ({ kind: "remove", address })
export const duplicate = (address) => ({ kind: "duplicate", address })
export const style = (address, property, value) => ({ kind: "style", address, property, value })
export const attribute = (address, name, value) => ({ kind: "attribute", address, name, value })
export const image = (to, index, src, alt) => ({ kind: "image", address: to, to, index, src, alt })

const pick = (source, keys) => {
  const out = {}
  for (const key of keys) {
    if (source && source[key] !== undefined) { out[key] = source[key] }
  }
  return out
}

const elementIndex = (host, node) => {
  const parent = host.parent(node)
  return parent ? host.elements(parent).indexOf(node) : -1
}

// What `invert` needs, read before `op` is applied.
export function capture(op, host) {
  const node = host.resolve(op.address)
  if (!node) { return null }
  switch (op.kind) {
    case "move":
    case "remove": {
      const parent = host.parent(node)
      return { parent: parent && host.address(parent), index: elementIndex(host, node), node }
    }
    case "resize":
      return { size: host.size(node) }
    case "content":
      return { segments: host.content(node) }
    case "style":
      return { value: host.style(node, op.property) }
    case "attribute":
      return { value: host.attribute(node, op.name) }
    case "duplicate":
    case "image":
    case "restore":
      return {}
    default:
      return null
  }
}

// The op that undoes `op`, given what `capture` read before it. `made` is the
// address `apply` gave a duplicate's copy or a new image.
export function invert(op, before, made) {
  switch (op.kind) {
    case "move":
      return move(op.address, before.parent, before.index)
    case "remove":
      return { kind: "restore", address: op.address, to: before.parent, index: before.index, node: before.node }
    case "restore":
      return remove(op.address)
    case "duplicate":
    case "image":
      return remove(made)
    case "resize": {
      const back = {}
      for (const key of SIZE) {
        if (op[key] !== undefined) { back[key] = before.size[key] ?? "" }
      }
      return resize(op.address, back)
    }
    case "content":
      return content(op.address, before.segments)
    case "style":
      return style(op.address, op.property, before.value)
    case "attribute":
      return attribute(op.address, op.name, before.value)
    default:
      throw new Error(`no inverse for ${op.kind}`)
  }
}

const contains = (host, ancestor, node) => {
  for (let at = node; at; at = host.parent(at)) {
    if (at === ancestor) { return true }
  }
  return false
}

// A write reaches every node its address renders: one template line in a loop
// is many elements.
const every = (host, op, node) => {
  const nodes = host.rendered ? host.rendered(op.address) : []
  return nodes.includes(node) ? nodes : [node, ...nodes]
}

export const SHARED = ["resize", "content", "style", "attribute"]

const clamp = (index, count) => Math.max(0, Math.min(Number.isInteger(index) ? index : count, count))

// Applies `op`. Returns `{ok: true, made?}`, or `{ok: false, reason}` when the
// tree cannot take it; a refused op leaves the tree unchanged.
export function apply(op, host) {
  const node = op.kind === "restore" ? null : host.resolve(op.address)
  if (op.kind !== "restore" && !node) { return { ok: false, reason: "missing" } }

  switch (op.kind) {
    case "move": {
      const target = host.resolve(op.to)
      if (!target) { return { ok: false, reason: "missing container" } }
      if (contains(host, node, target)) { return { ok: false, reason: "into itself" } }
      host.detach(node)
      host.insert(target, node, clamp(op.index, host.elements(target).length))
      return { ok: true }
    }
    case "remove":
      if (!host.parent(node)) { return { ok: false, reason: "root" } }
      host.detach(node)
      return { ok: true }
    case "restore": {
      const target = host.resolve(op.to)
      if (!target || !op.node) { return { ok: false, reason: "missing container" } }
      host.insert(target, op.node, clamp(op.index, host.elements(target).length))
      return { ok: true }
    }
    case "duplicate": {
      const parent = host.parent(node)
      if (!parent) { return { ok: false, reason: "root" } }
      const copy = host.clone(node)
      host.insert(parent, copy, elementIndex(host, node) + 1)
      return { ok: true, made: host.address(copy), node: copy }
    }
    case "image": {
      const made = host.create(node, "img", { src: op.src, alt: op.alt || "" })
      host.insert(node, made, clamp(op.index, host.elements(node).length))
      return { ok: true, made: host.address(made), node: made }
    }
    case "resize":
      for (const each of every(host, op, node)) { host.resize(each, pick(op, SIZE)) }
      return { ok: true }
    case "content":
      for (const each of every(host, op, node)) { host.setContent(each, op.segments) }
      return { ok: true }
    case "style":
      for (const each of every(host, op, node)) { host.setStyle(each, op.property, op.value) }
      return { ok: true }
    case "attribute":
      for (const each of every(host, op, node)) { host.setAttribute(each, op.name, op.value) }
      return { ok: true }
    default:
      return { ok: false, reason: "unknown" }
  }
}

// `op` without the live node a `restore` carries, for reporting.
export function plain(op) {
  if (!op || op.node === undefined) { return op }
  const { node: _node, ...rest } = op
  return rest
}
