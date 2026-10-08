let made = 0

export const random = (seed) => {
  let state = seed >>> 0 || 1
  const next = () => {
    state ^= state << 13; state >>>= 0
    state ^= state >>> 17
    state ^= state << 5; state >>>= 0
    return state / 4294967296
  }
  for (let i = 0; i < 8; i++) { next() }
  next.int = (lo, hi) => lo + Math.floor(next() * (hi - lo + 1))
  next.pick = (list) => list[Math.floor(next() * list.length)]
  return next
}

export const node = (id, children = [], extra = {}) => {
  const el = { id, parent: null, children: [], width: "", height: "", left: "", top: "", segments: [{ text: id }], styles: {}, attrs: {}, ...extra }
  for (const child of children) { child.parent = el; el.children.push(child) }
  return el
}

export const generate = (rand, depth = 3, prefix = "n") => {
  let count = 0
  const build = (level) => {
    const id = `${prefix}${count++}`
    const kids = level < depth ? Array.from({ length: rand.int(0, 3) }, () => build(level + 1)) : []
    return node(id, kids, { width: rand.pick(["", "10px", "50%"]) })
  }
  return build(0)
}

export const host = (root) => {
  const all = () => {
    const out = []
    const walk = (el) => { out.push(el); el.children.forEach(walk) }
    walk(root)
    return out
  }
  const copy = (el) => {
    const twin = node(`${el.id}~${++made}`, el.children.map(copy), {
      width: el.width, height: el.height, left: el.left, top: el.top, segments: el.segments.map((s) => ({ ...s })), styles: { ...el.styles }, attrs: { ...el.attrs }
    })
    return twin
  }
  return {
    all,
    resolve: (address) => all().find((el) => el.id === address) || null,
    address: (el) => el.id,
    parent: (el) => el.parent,
    elements: (el) => el.children.slice(),
    insert: (parent, el, index) => { parent.children.splice(index, 0, el); el.parent = parent },
    detach: (el) => {
      if (!el.parent) { return }
      el.parent.children.splice(el.parent.children.indexOf(el), 1)
      el.parent = null
    },
    clone: copy,
    size: (el) => ({ width: el.width, height: el.height, left: el.left, top: el.top }),
    resize: (el, size) => {
      for (const key of ["width", "height", "left", "top"]) {
        if (size[key] !== undefined) { el[key] = size[key] }
      }
    },
    content: (el) => el.segments.map((s) => ({ ...s })),
    setContent: (el, segments) => { el.segments = segments.map((s) => ({ ...s })) },
    style: (el, property) => el.styles[property] || "",
    setStyle: (el, property, value) => { el.styles[property] = value },
    attribute: (el, name) => (name in el.attrs ? el.attrs[name] : null),
    create: (_parent, tag, attributes) => node(`${tag}~${++made}`, [], { attrs: { ...attributes } }),
    setAttribute: (el, name, value) => {
      if (value == null) { delete el.attrs[name] } else { el.attrs[name] = value }
    }
  }
}

export const snapshot = (el) => ({
  id: el.id, width: el.width, height: el.height, left: el.left, top: el.top, segments: el.segments, styles: el.styles, attrs: el.attrs,
  children: el.children.map(snapshot)
})
