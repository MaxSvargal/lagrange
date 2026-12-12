// A page standing in for a LiveView product: a server answering every push and
// navigation after LATENCY ms, hooks mounted as LiveView mounts them, and the
// timings bench/paint.mjs reads.
import { Hook, install } from "/assets/js/index.js"

const LATENCY = 300
const link = (id, to) => `<a id="${id}" href="${to}" data-phx-link="redirect" data-phx-link-state="push">${to}</a>`
const pick = (value) =>
  `<button id="pick-${value}" data-optimistic-group="rows" data-optimistic-event="select" data-optimistic-value="${value}" data-optimistic-attribute="data-selected" data-selected="${value === "x"}">${value}</button>`

const pages = {
  "/a": () => `<h1>Page A</h1><nav>${link("to-b", "/b")} ${link("to-c", "/c")}</nav>${pick("x")}${pick("y")}
    <button id="flip" data-optimistic-group="flip" data-optimistic-event="flip" data-optimistic-value="on" data-optimistic-attribute="data-on" data-on="false">flip</button>
    <button id="stay" data-optimistic-group="stay" data-optimistic-event="stay" data-optimistic-value="on" data-optimistic-attribute="data-on" data-on="false" data-optimistic-offline="decline">stay</button>`,
  "/b": () => `<h1>Page B</h1><ul><li data-optimistic-record="tenant:t1:row:7">Row 7</li></ul>
    <p data-optimistic-sensitive>IBAN DE00</p><input type="password" value="hunter2">
    <input type="hidden" name="_csrf_token" value="csrf-form-secret"><button phx-click="go" id="go">Go</button>
    <script>window.leaked = true</script>${link("to-a", "/a")}`,
  "/c": () => `<h1>Page C</h1>${link("to-a2", "/a")}`
}
const render = (path) => (pages[path] || (() => `<h1>Missing ${path}</h1>`))()

const results = {}
const waiters = {}
const hooks = []
const bench = {
  connected: true,
  sent: [],
  reply: () => ({ ok: true }),
  results,
  result: (name) => (name in results ? Promise.resolve(results[name]) : new Promise((resolve, reject) => {
    waiters[name] = resolve
    setTimeout(() => reject(new Error(`no ${name} was painted`)), 5000)
  })),
  arm,
  back,
  reconnect: () => { bench.connected = true; for (const hook of hooks) { if (!hook.gone) { hook.reconnected() } } },
  stored,
  until: (check) => until(check, String(check)),
  shellStored,
  cleared
}
window.bench = bench

function record(name, value) {
  results[name] = value
  waiters[name]?.(value)
}

function mount(root) {
  for (const el of root.querySelectorAll("[data-optimistic-group]")) {
    const hook = Object.assign(Object.create(Hook), {
      el,
      liveSocket: { isConnected: () => bench.connected },
      pushEvent: (event, payload) => server(event, payload),
      js: () => ({ exec() {} })
    })
    hook.mounted()
    hooks.push(hook)
  }
}

function server(event, payload) {
  if (!bench.connected) { return new Promise(() => {}) }
  bench.sent.push({ event, payload })
  return new Promise((resolve) => setTimeout(() => resolve(bench.reply(event, payload)), LATENCY))
}

function replaceMain(path) {
  const old = document.querySelector("[data-phx-main]")
  for (const hook of hooks) { if (old.contains(hook.el)) { hook.destroyed() } }
  const next = old.cloneNode(false)
  next.innerHTML = render(path)
  old.replaceWith(next)
  mount(next)
}

window.addEventListener("click", (event) => {
  const live = event.target.closest?.("a[data-phx-link]")
  if (!live) { return }
  event.preventDefault()
  const to = new URL(live.href).pathname
  window.dispatchEvent(new CustomEvent("phx:page-loading-start", { detail: { kind: "redirect", to } }))
  setTimeout(() => {
    replaceMain(to)
    history.pushState({}, "", to)
    window.dispatchEvent(new CustomEvent("phx:page-loading-stop", { detail: { kind: "redirect", to } }))
  }, LATENCY)
})
window.addEventListener("popstate", () => setTimeout(() => replaceMain(location.pathname), LATENCY))

function frameAfter(name, t0, done) {
  if (done()) { return requestAnimationFrame(() => record(name, performance.now() - t0)) }
  const observer = new MutationObserver(() => {
    if (!done()) { return }
    observer.disconnect()
    requestAnimationFrame(() => record(name, performance.now() - t0))
  })
  observer.observe(document.body, { subtree: true, childList: true, attributes: true })
}

function arm(name, selector, done) {
  delete results[name]
  window.addEventListener("click", function once(event) {
    if (!event.target.closest?.(selector)) { return }
    window.removeEventListener("click", once, true)
    frameAfter(name, event.timeStamp, () => new Function(`return (${done})`)()())
  }, true)
}

function back(name, done) {
  delete results[name]
  const t0 = performance.now()
  history.back()
  frameAfter(name, t0, () => new Function(`return (${done})`)()())
}

function idbRows() {
  return new Promise((resolve, reject) => {
    const request = indexedDB.open("live-optimistic", 1)
    request.onupgradeneeded = () => request.result.createObjectStore("snapshots")
    request.onerror = () => reject(request.error)
    request.onsuccess = () => {
      const tx = request.result.transaction("snapshots", "readonly")
      const keys = tx.objectStore("snapshots").getAllKeys()
      const values = tx.objectStore("snapshots").getAll()
      tx.oncomplete = () => { request.result.close(); resolve(keys.result.map((key, at) => [key, values.result[at]])) }
    }
  })
}

async function until(check, what) {
  const deadline = performance.now() + 5000
  for (;;) {
    const value = await check()
    if (value) { return value }
    if (performance.now() > deadline) { throw new Error(`timed out waiting for ${what}`) }
    await new Promise((resolve) => setTimeout(resolve, 25))
  }
}

function stored(path) {
  return until(async () => (await idbRows()).find(([key]) => key.endsWith(`|${path}`)), `the snapshot of ${path}`)
}

function shellStored() {
  return until(async () => {
    const shell = await caches.match("/live_optimistic/shell")
    const assets = await (await caches.open("live-optimistic-assets")).keys()
    return shell && navigator.serviceWorker.controller && assets.some((r) => r.url.endsWith("/bench/harness.js")) &&
      { shell: await shell.text(), assets: assets.map((r) => new URL(r.url).pathname) }
  }, "the stored shell and assets")
}

async function cleared() {
  return {
    rows: (await idbRows()).length,
    pages: await caches.has("live-optimistic-pages"),
    assets: await caches.has("live-optimistic-assets")
  }
}

const main = document.querySelector("[data-phx-main]")
if (main) {
  main.innerHTML = render(location.pathname)
  mount(main)
}
window.benchReady = install().then((snapshots) => {
  if (!main) { requestAnimationFrame(() => record("offline", performance.now())) }
  return Boolean(snapshots)
})
