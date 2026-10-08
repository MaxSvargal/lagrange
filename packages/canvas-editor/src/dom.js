// The ops host over a live document, through the adapter's addressing.
import { read, write } from "./segments.js"

export function createDomHost(adapter) {
  const elements = (el) => Array.from(el.children)

  return {
    resolve: (address) => (address == null ? null : adapter.resolve(address)[0] || null),
    rendered: (address) => (address == null ? [] : adapter.resolve(address)),
    address: (el) => adapter.address(el),
    parent: (el) => {
      const parent = el.parentElement
      return parent && parent !== el.ownerDocument.documentElement ? parent : (parent || null)
    },
    elements,
    insert(parent, el, index) {
      const at = elements(parent)[index] || null
      parent.insertBefore(el, at)
    },
    detach: (el) => el.remove(),
    clone(el) {
      const copy = el.cloneNode(true)
      if (adapter.copied) { adapter.copied(copy, null) }
      return copy
    },
    size: (el) => ({ width: el.style.width, height: el.style.height, left: el.style.left, top: el.style.top }),
    resize(el, size) {
      for (const key of ["width", "height", "left", "top"]) {
        if (size[key] !== undefined) { el.style[key] = size[key] }
      }
      if (el.getAttribute("style") === "") { el.removeAttribute("style") }
    },
    content: (el) => (adapter.segments ? adapter.segments(el) : read(el.childNodes)),
    setContent: (el, segments) => write(el, segments),
    style: (el, property) => el.style.getPropertyValue(property),
    setStyle(el, property, value) {
      if (value === "" || value == null) { el.style.removeProperty(property) } else { el.style.setProperty(property, value) }
      if (el.getAttribute("style") === "") { el.removeAttribute("style") }
    },
    attribute: (el, name) => el.getAttribute(name),
    create(parent, tag, attributes) {
      const el = parent.ownerDocument.createElement(tag)
      for (const [name, value] of Object.entries(attributes)) { el.setAttribute(name, value) }
      return el
    },
    setAttribute(el, name, value) {
      if (value == null) { el.removeAttribute(name) } else { el.setAttribute(name, value) }
    }
  }
}

export const px = (n) => `${Math.round(n)}px`
