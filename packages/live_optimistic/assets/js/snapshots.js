// Rendered main views of visited locations, one scope and build at a time
// (web-shell/FR-1956, FR-1957, FR-1960), read from memory and written behind
// to a backend: { stamp, setStamp, entries, put, delete, clear }.
export const LIMIT = 50

export async function openSnapshots(backend, { scope, build }) {
  const stamp = scope ? `${scope}|${build}` : ""
  if ((await backend.stamp()) !== stamp || !scope) {
    await backend.clear()
    if (scope) { await backend.setStamp(stamp) }
  }

  const prefix = `${stamp}|`
  const shown = new Map()
  if (scope) {
    for (const [key, snapshot] of await backend.entries()) {
      if (key.startsWith(prefix)) { shown.set(key.slice(prefix.length), snapshot) }
    }
  }

  const drop = (path) => {
    shown.delete(path)
    return backend.delete(prefix + path)
  }

  return {
    get: (path) => shown.get(path),

    async put(path, snapshot) {
      if (!scope || (await backend.stamp()) !== stamp) { return }
      shown.delete(path)
      shown.set(path, snapshot)
      await backend.put(prefix + path, snapshot)
      const oldest = [...shown].sort(([, a], [, b]) => a.at - b.at).slice(0, Math.max(0, shown.size - LIMIT))
      await Promise.all(oldest.map(([old]) => drop(old)))
    },

    invalidate({ records = [], all = false } = {}) {
      const changed = new Set(records)
      const hit = [...shown].filter(([, { records: named }]) => all || named.some((key) => changed.has(key)))
      return Promise.all(hit.map(([path]) => drop(path)))
    },

    forget() {
      shown.clear()
      return backend.clear()
    }
  }
}

export function recordsOf(root) {
  const keys = new Set()
  for (const el of root.querySelectorAll("[data-optimistic-record]")) {
    for (const key of el.dataset.optimisticRecord.split(/\s+/)) { if (key) { keys.add(key) } }
  }
  return [...keys]
}

const DROPPED = "script, input[name='_csrf_token']"

export function clean(el) {
  const copy = el.cloneNode(true)
  for (const dropped of copy.querySelectorAll(DROPPED)) { dropped.remove() }
  for (const hidden of copy.querySelectorAll("[data-optimistic-sensitive]")) {
    hidden.replaceChildren()
    hidden.removeAttribute("value")
  }
  for (const secret of copy.querySelectorAll("input[type='password']")) { secret.removeAttribute("value") }
  for (const node of [copy, ...copy.querySelectorAll("*")]) {
    for (const name of node.getAttributeNames()) {
      if (name === "id" || name.startsWith("phx-") || name.startsWith("data-phx-")) { node.removeAttribute(name) }
    }
  }
  return copy.outerHTML
}
