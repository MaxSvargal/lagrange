class Listeners {
  constructor() { this.listeners = [] }
  addEventListener(type, fn, capture) { this.listeners.push({ type, fn, capture: Boolean(capture) }) }
  removeEventListener(type, fn, capture) {
    this.listeners = this.listeners.filter((l) => !(l.type === type && l.fn === fn && l.capture === Boolean(capture)))
  }
  fire(type, event) { for (const l of this.listeners.filter((each) => each.type === type)) { l.fn(event) } }
  dispatchEvent(event) { this.fire(event.type, event); return true }
}

class Text {
  constructor(doc, data) { this.ownerDocument = doc; this.data = data; this.parentNode = null; this.nodeType = 3 }
  get textContent() { return this.data }
  cloneNode() { return new Text(this.ownerDocument, this.data) }
}

class Element extends Listeners {
  constructor(doc, name) {
    super()
    this.ownerDocument = doc
    this.localName = name
    this.nodeType = 1
    this.childNodes = []
    this.parentNode = null
    this.attrs = new Map()
    this.dataset = {}
    const style = {}
    Object.defineProperties(style, {
      setProperty: { value: (k, v) => { style[k] = v } },
      removeProperty: { value: (k) => { delete style[k] } },
      getPropertyValue: { value: (k) => style[k] || "" }
    })
    this.style = style
  }

  get children() { return this.childNodes.filter((n) => n.nodeType === 1) }
  get firstChild() { return this.childNodes[0] || null }
  get firstElementChild() { return this.children[0] || null }
  get parentElement() { return this.parentNode && this.parentNode.nodeType === 1 ? this.parentNode : null }
  get isConnected() {
    let node = this
    while (node.parentNode) { node = node.parentNode }
    return node === this.ownerDocument.documentElement
  }
  get attributes() { return Array.from(this.attrs, ([name, value]) => ({ name, value })) }
  get textContent() { return this.childNodes.map((n) => n.textContent).join("") }
  set textContent(text) { this.childNodes = []; this.appendChild(new Text(this.ownerDocument, text)) }
  set tabIndex(value) { this.setAttribute("tabindex", String(value)) }

  getAttribute(name) { return this.attrs.has(name) ? this.attrs.get(name) : null }
  setAttribute(name, value) { this.attrs.set(name, String(value)) }
  removeAttribute(name) { this.attrs.delete(name) }
  hasAttribute(name) { return this.attrs.has(name) }

  appendChild(node) { return this.insertBefore(node, null) }
  insertBefore(node, ref) {
    if (node.parentNode) { node.parentNode.removeChild(node) }
    const at = ref ? this.childNodes.indexOf(ref) : -1
    if (at < 0) { this.childNodes.push(node) } else { this.childNodes.splice(at, 0, node) }
    node.parentNode = this
    return node
  }
  removeChild(node) {
    this.childNodes.splice(this.childNodes.indexOf(node), 1)
    node.parentNode = null
    return node
  }
  remove() { if (this.parentNode) { this.parentNode.removeChild(this) } }
  contains(node) {
    for (let at = node; at; at = at.parentNode) { if (at === this) { return true } }
    return false
  }
  compareDocumentPosition(other) {
    if (other === this) { return 0 }
    const order = []
    const walk = (node) => { order.push(node); (node.childNodes || []).forEach(walk) }
    let root = this
    while (root.parentNode) { root = root.parentNode }
    walk(root)
    if (this.contains(other)) { return 20 }
    if (other.contains(this)) { return 10 }
    return order.indexOf(other) > order.indexOf(this) ? 4 : 2
  }
  cloneNode(deep) {
    const copy = new Element(this.ownerDocument, this.localName)
    for (const [k, v] of this.attrs) { copy.attrs.set(k, v) }
    if (deep) { for (const child of this.childNodes) { copy.appendChild(child.cloneNode(true)) } }
    return copy
  }
  attachShadow() { return new Element(this.ownerDocument, "#shadow") }
  matches() { return false }
  focus() {}
  getBoundingClientRect() { return { left: 0, top: 0, width: 0, height: 0 } }
}

export function createDocument() {
  const view = new Listeners()
  const doc = new Listeners()
  doc.defaultView = view
  doc.createElement = (name) => new Element(doc, name)
  doc.createElementNS = (_namespace, name) => new Element(doc, name)
  doc.createTextNode = (data) => new Text(doc, data)
  doc.createRange = () => ({ setStart() {}, setEnd() {}, cloneContents: () => doc.createElement("#fragment") })
  doc.getSelection = () => ({ rangeCount: 0, removeAllRanges() {}, addRange() {} })
  doc.elementsFromPoint = () => []
  doc.documentElement = doc.createElement("html")
  doc.head = doc.documentElement.appendChild(doc.createElement("head"))
  doc.body = doc.documentElement.appendChild(doc.createElement("body"))

  view.ResizeObserver = class { observe() {} disconnect() {} }
  view.MutationObserver = class { observe() {} disconnect() {} }
  view.CustomEvent = class { constructor(type, { detail } = {}) { this.type = type; this.detail = detail } }
  view.requestAnimationFrame = () => 1
  view.cancelAnimationFrame = () => {}
  view.getComputedStyle = () => ({ position: "static" })
  view.focus = () => {}
  return doc
}

// An element from nested arrays: [name, {attrs}, ...children], a string for text.
export function build(doc, tree) {
  if (typeof tree === "string") { return doc.createTextNode(tree) }
  const [name, attrs = {}, ...children] = tree
  const el = doc.createElement(name)
  for (const [k, v] of Object.entries(attrs)) { el.setAttribute(k, v) }
  for (const child of children) { el.appendChild(build(doc, child)) }
  return el
}

export const markup = (node) => {
  if (node.nodeType === 3) { return node.data }
  const attrs = node.attributes.filter((a) => a.name !== "contenteditable").map((a) => ` ${a.name}="${a.value}"`).join("")
  return `<${node.localName}${attrs}>${node.childNodes.map(markup).join("")}</${node.localName}>`
}
