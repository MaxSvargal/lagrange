// The shell around the live main view: paints a visited location at once,
// keeps its snapshot, opens it offline and wipes it with the scope
// (web-shell/FR-1955 to FR-1958, FR-1960). The root layout carries the
// element marked `data-optimistic-shell`; `install()` runs at page load.
import { clean, openSnapshots, recordsOf } from "./snapshots.js"

const STAMP = "live_optimistic:scope"
const DATABASE = "live-optimistic"
const PAGES = "live-optimistic-pages"
const ASSETS = "live-optimistic-assets"
const SHELL_URL = "/live_optimistic/shell"
const WORKER = "/live_optimistic_sw.js"
const SETTLE_MS = 250
const GUARD_MS = 5000
const HOVER_MS = 65
const UNSETTLED = ".phx-loading, .phx-error, .phx-client-error, .phx-server-error"

export async function install() {
  const shell = document.querySelector("[data-optimistic-shell]")
  if (!shell || !window.isSecureContext || !window.indexedDB || !window.caches) { return null }

  const raw = shell.dataset.optimisticScope || ""
  const scope = raw ? await digest(raw) : ""
  const snapshots = await openSnapshots(storage(), { scope, build: shell.dataset.optimisticBuild || "" })

  if (shell.hasAttribute("data-optimistic-offline-shell")) {
    openOffline(shell, snapshots)
  } else {
    navigator.serviceWorker?.register(WORKER).catch(() => {})
    watch(shell, snapshots, raw)
  }
  return snapshots
}

async function digest(text) {
  const bytes = new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(text)))
  return [...bytes].map((byte) => byte.toString(16).padStart(2, "0")).join("")
}

function storage() {
  const opened = new Promise((resolve, reject) => {
    const request = indexedDB.open(DATABASE, 1)
    request.onupgradeneeded = () => request.result.createObjectStore("snapshots")
    request.onsuccess = () => resolve(request.result)
    request.onerror = () => reject(request.error)
  })
  const run = (mode, work) => opened.then((db) => new Promise((resolve, reject) => {
    const tx = db.transaction("snapshots", mode)
    const result = work(tx.objectStore("snapshots"))
    tx.oncomplete = () => resolve(Array.isArray(result) ? result.map((r) => r.result) : result.result)
    tx.onerror = () => reject(tx.error)
  }))

  return {
    stamp: async () => localStorage.getItem(STAMP),
    setStamp: async (stamp) => localStorage.setItem(STAMP, stamp),
    entries: async () => {
      const [keys, values] = await run("readonly", (store) => [store.getAllKeys(), store.getAll()])
      return keys.map((key, at) => [key, values[at]])
    },
    put: (key, value) => run("readwrite", (store) => store.put(value, key)),
    delete: (key) => run("readwrite", (store) => store.delete(key)),
    clear: async () => {
      localStorage.removeItem(STAMP)
      await run("readwrite", (store) => store.clear())
      await Promise.all([caches.delete(PAGES), caches.delete(ASSETS)])
    }
  }
}

const here = () => location.pathname + location.search

function showAll(selector) {
  for (const el of document.querySelectorAll(selector)) {
    el.hidden = false
    el.classList.remove("hidden")
  }
}

function hideAll(selector) {
  for (const el of document.querySelectorAll(selector)) {
    el.hidden = true
    el.classList.add("hidden")
  }
}

function snapshotEl(snapshot) {
  const el = document.createElement("div")
  el.setAttribute("data-optimistic-snapshot", "")
  el.inert = true
  el.innerHTML = snapshot.html
  return el
}

function openOffline(shell, snapshots) {
  showAll("[data-optimistic-offline-badge]")
  const snapshot = snapshots.get(here())
  if (snapshot) {
    shell.replaceChildren(snapshotEl(snapshot))
    performance.mark("live_optimistic:paint")
  } else {
    showAll("[data-optimistic-unsaved]")
  }
  window.addEventListener("online", () => location.reload())
}

function liveLink(event) {
  const link = event.target?.closest?.("a[data-phx-link]")
  if (!link || link.target === "_blank" || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) { return null }
  const url = new URL(link.href, location.href)
  return url.origin === location.origin ? { link, path: url.pathname + url.search } : null
}

function watch(shell, snapshots, raw) {
  const style = document.createElement("style")
  style.textContent = "[data-optimistic-painting] [data-phx-main]{display:none!important}"
  document.head.append(style)

  let painted = null
  let guard = null
  let pending = null
  let shellStored = false
  const busy = new Set()

  const endPaint = () => {
    clearTimeout(guard)
    painted?.remove()
    painted = null
    shell.removeAttribute("data-optimistic-painting")
  }

  const endNavigation = () => {
    endPaint()
    for (const link of busy) { link.removeAttribute("aria-busy") }
    busy.clear()
  }

  const paint = (path) => {
    const snapshot = snapshots.get(path)
    const main = shell.querySelector("[data-phx-main]")
    if (!snapshot || !main) { return }
    endPaint()
    painted = snapshotEl(snapshot)
    main.after(painted)
    shell.setAttribute("data-optimistic-painting", "")
    performance.mark("live_optimistic:paint")
    guard = setTimeout(endPaint, GUARD_MS)
  }

  const capture = () => {
    const main = shell.querySelector("[data-phx-main]")
    if (painted || !navigator.onLine || !raw || !main || main.matches(UNSETTLED)) { return }
    snapshots.put(here(), { html: clean(main), records: recordsOf(main), at: Date.now() })
    if (!shellStored) {
      shellStored = true
      storeShell().catch(() => { shellStored = false })
    }
  }

  const ours = (node) => painted !== null && (node === painted || painted.contains(node))

  new MutationObserver((records) => {
    const outside = records.filter((record) =>
      !ours(record.target) && ![...record.addedNodes, ...record.removedNodes].every(ours))
    if (outside.length === 0) { return }
    if (painted) { endPaint() }
    clearTimeout(pending)
    pending = setTimeout(capture, SETTLE_MS)
  }).observe(shell, { childList: true, subtree: true, characterData: true })

  document.addEventListener("click", (event) => {
    if (event.target?.closest?.("[data-optimistic-forget]")) { snapshots.forget() }
    const live = event.button === 0 ? liveLink(event) : null
    if (!live || live.path === here()) { return }
    live.link.setAttribute("aria-busy", "true")
    busy.add(live.link)
    paint(live.path)
  }, true)

  window.addEventListener("popstate", () => paint(here()))
  window.addEventListener("phx:page-loading-stop", endNavigation)
  window.addEventListener("phx:live_optimistic:invalidate", (event) => snapshots.invalidate(event.detail || {}))
  window.addEventListener("offline", () => showAll("[data-optimistic-offline-badge]"))
  window.addEventListener("online", () => hideAll("[data-optimistic-offline-badge]"))
  if (!navigator.onLine) { showAll("[data-optimistic-offline-badge]") }

  if (shell.hasAttribute("data-optimistic-prefetch")) { prefetching(snapshots, raw) }
  pending = setTimeout(capture, SETTLE_MS)
}

function prefetching(snapshots, raw) {
  const fetched = new Set()
  let timer = null

  const fetchOnce = (path) => {
    if (fetched.has(path) || snapshots.get(path) || !navigator.onLine) { return }
    fetched.add(path)
    fetch(path, { credentials: "same-origin" })
      .then((response) => (response.ok ? response.text() : ""))
      .then((html) => {
        const page = new DOMParser().parseFromString(html, "text/html")
        const main = page.querySelector("[data-optimistic-shell] [data-phx-main]")
        const scope = page.querySelector("[data-optimistic-shell]")?.dataset.optimisticScope
        if (main && scope === raw) { snapshots.put(path, { html: clean(main), records: recordsOf(main), at: Date.now() }) }
      })
      .catch(() => {})
  }

  const hover = (event) => {
    const live = liveLink(event)
    if (!live) { return }
    clearTimeout(timer)
    timer = setTimeout(() => fetchOnce(live.path), event.type === "focusin" ? 0 : HOVER_MS)
  }

  document.addEventListener("pointerover", hover)
  document.addEventListener("focusin", hover)
  document.addEventListener("pointerout", () => clearTimeout(timer))
}

async function storeShell() {
  const page = document.documentElement.cloneNode(true)
  const shell = page.querySelector("[data-optimistic-shell]")
  shell.replaceChildren()
  shell.removeAttribute("data-optimistic-painting")
  shell.setAttribute("data-optimistic-offline-shell", "")
  for (const meta of page.querySelectorAll("meta[name='csrf-token']")) { meta.setAttribute("content", "") }
  for (const token of page.querySelectorAll("input[name='_csrf_token']")) { token.removeAttribute("value") }
  for (const hidden of page.querySelectorAll("[data-optimistic-sensitive]")) { hidden.replaceChildren() }
  for (const added of page.querySelectorAll("style")) { if (added.textContent.includes("data-optimistic-painting")) { added.remove() } }

  const cache = await caches.open(PAGES)
  await cache.put(SHELL_URL, new Response(`<!DOCTYPE html>\n${page.outerHTML}`, {
    headers: { "content-type": "text/html; charset=utf-8" }
  }))

  const listed = document.querySelectorAll("script[src], link[rel='stylesheet'][href], link[rel='manifest'][href], link[rel='preload'][as='font'][href], link[rel='modulepreload'][href]")
  const urls = [...listed].map((el) => el.src || el.href).filter((url) => new URL(url).origin === location.origin)
  const registration = await navigator.serviceWorker?.ready
  registration?.active?.postMessage({ type: "precache", urls })
}
