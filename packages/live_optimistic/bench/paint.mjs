// Drives Chromium over the DevTools protocol through bench/harness.html and
// reports press to first paint for a press, a visited navigation, back and an
// offline open (web-shell/FR-1955, FR-1958, FR-1959, FR-1960). Exits 0 when
// every check holds and every timing meets its target, 1 otherwise, 2 when no
// Chromium is found (CHROMIUM names one).
import { spawn } from "node:child_process"
import fs from "node:fs"
import http from "node:http"
import os from "node:os"
import path from "node:path"
import { fileURLToPath } from "node:url"

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..")
const TARGETS = { press: 33, navigation: 33, back: 33, offline: 500 }
const TYPES = { ".js": "text/javascript", ".mjs": "text/javascript", ".css": "text/css", ".html": "text/html" }

function routed(url) {
  const { pathname } = new URL(url, "http://bench")
  if (pathname === "/live_optimistic_sw.js") { return path.join(root, "assets/js/sw.js") }
  if (/^\/assets\/js\/[\w.]+\.js$/.test(pathname)) { return path.join(root, pathname) }
  if (/^\/bench\/harness\.(js|css)$/.test(pathname)) { return path.join(root, pathname) }
  return path.join(root, "bench/harness.html")
}

function serve(port) {
  const sockets = new Set()
  const server = http.createServer((request, response) => {
    const file = routed(request.url)
    const headers = { "content-type": TYPES[path.extname(file)], "cache-control": "no-cache" }
    if (file.endsWith("sw.js")) { headers["service-worker-allowed"] = "/" }
    response.writeHead(200, headers)
    response.end(fs.readFileSync(file))
  })
  server.on("connection", (socket) => {
    sockets.add(socket)
    socket.on("close", () => sockets.delete(socket))
  })
  return new Promise((resolve) => server.listen(port, "127.0.0.1", () => resolve({
    port: server.address().port,
    stop: () => new Promise((done) => { for (const socket of sockets) { socket.destroy() } server.close(done) })
  })))
}

function chromium() {
  const cache = path.join(os.homedir(), ".cache/ms-playwright")
  const cached = fs.existsSync(cache)
    ? fs.readdirSync(cache).filter((dir) => /^chromium-\d+$/.test(dir)).sort().reverse()
      .flatMap((dir) => ["chrome-linux64/chrome", "chrome-linux/chrome"].map((bin) => path.join(cache, dir, bin)))
    : []
  const onPath = (process.env.PATH || "").split(":")
    .flatMap((dir) => ["chromium", "chromium-browser", "google-chrome"].map((bin) => path.join(dir, bin)))
  return [process.env.CHROMIUM, ...onPath, ...cached].find((bin) => bin && fs.existsSync(bin))
}

function launch(bin, profile) {
  const child = spawn(bin, ["--headless=new", "--remote-debugging-port=0", `--user-data-dir=${profile}`,
    "--no-first-run", "--no-default-browser-check", "--no-sandbox", "about:blank"], { stdio: ["ignore", "ignore", "pipe"] })
  return new Promise((resolve, reject) => {
    let seen = ""
    child.stderr.on("data", (chunk) => {
      seen += chunk
      const found = seen.match(/DevTools listening on (ws:\/\/\S+)/)
      if (found) { resolve({ child, url: found[1] }) }
    })
    child.on("exit", (code) => reject(new Error(`chromium exited ${code}: ${seen.slice(0, 500)}`)))
  })
}

class Cdp {
  static open(url) {
    const ws = new WebSocket(url)
    return new Promise((resolve, reject) => {
      ws.onopen = () => resolve(new Cdp(ws))
      ws.onerror = () => reject(new Error(`no DevTools connection at ${url}`))
    })
  }

  constructor(ws) {
    this.ws = ws
    this.next = 0
    this.calls = new Map()
    this.handlers = new Set()
    ws.onmessage = ({ data }) => {
      const message = JSON.parse(data)
      const call = this.calls.get(message.id)
      if (call) {
        this.calls.delete(message.id)
        if (message.error) { call.reject(new Error(message.error.message)) } else { call.resolve(message.result) }
      } else {
        for (const handler of this.handlers) { handler(message) }
      }
    }
  }

  send(method, params = {}, sessionId = undefined) {
    const id = ++this.next
    this.ws.send(JSON.stringify({ id, method, params, sessionId }))
    return new Promise((resolve, reject) => this.calls.set(id, { resolve, reject }))
  }

  once(method, sessionId) {
    return new Promise((resolve) => {
      const handler = (message) => {
        if (message.method !== method || message.sessionId !== sessionId) { return }
        this.handlers.delete(handler)
        resolve(message.params)
      }
      this.handlers.add(handler)
    })
  }
}

async function tab(cdp) {
  const { targetId } = await cdp.send("Target.createTarget", { url: "about:blank" })
  const { sessionId } = await cdp.send("Target.attachToTarget", { targetId, flatten: true })
  await cdp.send("Page.enable", {}, sessionId)
  await cdp.send("Runtime.enable", {}, sessionId)

  const evaluate = async (expression) => {
    const answer = await cdp.send("Runtime.evaluate", { expression, awaitPromise: true, returnByValue: true }, sessionId)
    if (answer.exceptionDetails) {
      throw new Error(`${expression}: ${answer.exceptionDetails.exception?.description || answer.exceptionDetails.text}`)
    }
    return answer.result.value
  }

  return {
    evaluate,
    until: (expression) => evaluate(`bench.until(async () => ${expression})`),
    async open(url) {
      const loaded = cdp.once("Page.loadEventFired", sessionId)
      await cdp.send("Page.navigate", { url }, sessionId)
      await loaded
      return evaluate("window.benchReady")
    },
    async click(selector) {
      const at = await evaluate(`(() => {
        const box = document.querySelector(${JSON.stringify(selector)}).getBoundingClientRect()
        return { x: box.x + box.width / 2, y: box.y + box.height / 2 }
      })()`)
      for (const type of ["mousePressed", "mouseReleased"]) {
        await cdp.send("Input.dispatchMouseEvent", { type, ...at, button: "left", clickCount: 1 }, sessionId)
      }
    }
  }
}

const checks = []
const check = (id, ok, detail = "") => checks.push({ id, ok: Boolean(ok), detail })

async function run(page, base, server) {
  const timings = {}

  await page.open(`${base}/a`)
  await page.evaluate(`bench.arm("press", "#pick-y", () => document.querySelector("#pick-y").dataset.selected === "true")`)
  await page.click("#pick-y")
  timings.press = await page.evaluate(`bench.result("press")`)
  check("web-shell/FR-1955 a press is drawn and busy before its reply",
    await page.evaluate(`document.querySelector("#pick-y").getAttribute("aria-busy") === "true" && bench.sent.length === 1`))
  await page.until(`!document.querySelector("#pick-y").hasAttribute("aria-busy")`)

  await page.evaluate(`window.toB = document.querySelector("#to-b");
    bench.arm("busy", "#to-b", () => window.toB.getAttribute("aria-busy") === "true")`)
  await page.click("#to-b")
  timings.busy = await page.evaluate(`bench.result("busy")`)
  check("web-shell/FR-1955/S2 an unvisited location marks the link and paints nothing",
    await page.evaluate(`!document.querySelector("[data-optimistic-snapshot]")`))
  await page.until(`location.pathname === "/b" && document.querySelector("[data-phx-main] h1").textContent === "Page B"`)
  check("web-shell/FR-1955/S2 the mark is gone when the navigation ends", await page.evaluate(`!window.toB.hasAttribute("aria-busy")`))

  const [, snapshot] = await page.evaluate(`bench.stored("/b")`)
  const leaks = ["IBAN DE00", "hunter2", "csrf-form-secret", "session-secret", "<script", " id=", "phx-"]
    .filter((secret) => snapshot.html.includes(secret))
  check("web-shell/FR-1960/S3 a sensitive field never reaches storage",
    leaks.length === 0 && snapshot.html.includes("Row 7"), leaks.join(", "))
  check("web-shell/FR-1956 a snapshot names its records", JSON.stringify(snapshot.records) === `["tenant:t1:row:7"]`)

  await page.click("#to-a")
  await page.until(`location.pathname === "/a" && document.querySelector("[data-phx-main] h1").textContent === "Page A" &&
    !document.querySelector("[data-optimistic-snapshot]")`)
  await page.evaluate(`bench.arm("navigation", "#to-b", () => Boolean(document.querySelector("[data-optimistic-snapshot]")))`)
  await page.click("#to-b")
  timings.navigation = await page.evaluate(`bench.result("navigation")`)
  check("web-shell/FR-1955/S1 a visited location paints inert before the server answers", await page.evaluate(`(() => {
    const shown = document.querySelector("[data-optimistic-snapshot]")
    const main = document.querySelector("[data-phx-main]")
    return shown.inert && shown.textContent.includes("Page B") && getComputedStyle(main).display === "none" &&
      main.querySelector("h1").textContent === "Page A"
  })()`))
  await page.until(`location.pathname === "/b" && !document.querySelector("[data-optimistic-snapshot]") &&
    getComputedStyle(document.querySelector("[data-phx-main]")).display !== "none" &&
    document.querySelector("[data-phx-main] h1").textContent === "Page B"`)
  check("web-shell/FR-1955/S1 the live view replaces the snapshot", true)

  await page.evaluate(`bench.back("back", () => Boolean(document.querySelector("[data-optimistic-snapshot]")?.textContent.includes("Page A")))`)
  timings.back = await page.evaluate(`bench.result("back")`)
  check("web-shell/FR-1955/S3 back paints the previous location before it arrives",
    await page.evaluate(`document.querySelector("[data-phx-main] h1").textContent === "Page B"`))
  await page.until(`!document.querySelector("[data-optimistic-snapshot]") && document.querySelector("[data-phx-main] h1").textContent === "Page A"`)

  await page.evaluate(`bench.connected = false; bench.sent.length = 0`)
  await page.click("#flip")
  check("web-shell/FR-1959 an offline press is drawn pending and queued", await page.evaluate(`(() => {
    const flip = document.querySelector("#flip")
    return flip.dataset.on === "true" && flip.dataset.optimisticQueued === "true" && bench.sent.length === 0
  })()`))
  await page.click("#stay")
  check("web-shell/FR-1959/S3 a declining control keeps today's behaviour", await page.evaluate(`
    document.querySelector("#stay").dataset.on === "false" && !document.querySelector("[data-optimistic-notice]").hidden && bench.sent.length === 0`))
  await page.evaluate(`bench.reconnect()`)
  await page.until(`!document.querySelector("#flip").hasAttribute("data-optimistic-queued")`)
  check("web-shell/FR-1959/S1 a queued press replays with its key", await page.evaluate(`
    bench.sent.length === 1 && bench.sent[0].event === "flip" && typeof bench.sent[0].payload.optimistic_key === "string" &&
    document.querySelector("#flip").dataset.on === "true"`))

  await page.evaluate(`bench.connected = false; bench.reply = () => ({ ok: false, reason: "No right to change fields" })`)
  await page.click("#pick-y")
  await page.evaluate(`bench.reconnect()`)
  await page.until(`!document.querySelector("#pick-y").hasAttribute("data-optimistic-queued")`)
  check("web-shell/FR-1959/S2 a refused replay restores and tells why", await page.evaluate(`(() => {
    const refusal = document.querySelector("[data-optimistic-refusal]")
    return document.querySelector("#pick-y").dataset.selected === "false" && document.querySelector("#pick-x").dataset.selected === "true" &&
      !refusal.hidden && refusal.textContent === "No right to change fields"
  })()`))
  await page.evaluate(`bench.reply = () => ({ ok: true })`)

  const stored = await page.evaluate(`bench.shellStored()`)
  const shellLeaks = ["csrf-meta-secret", "csrf-form-secret", "session-secret", "Page A"].filter((secret) => stored.shell.includes(secret))
  check("web-shell/FR-1960/S3 the stored shell holds no token and no content",
    shellLeaks.length === 0 && stored.shell.includes("data-optimistic-offline-shell"), shellLeaks.join(", "))
  await page.open(`${base}/a`)
  await page.until(`caches.open("live-optimistic-assets").then((c) => c.keys()).then((keys) => keys.some((r) => r.url.endsWith("/assets/js/shell.js")))`)

  await server.stop()
  await page.open(`${base}/b`)
  timings.offline = await page.evaluate(`bench.result("offline")`)
  check("web-shell/FR-1958/S1 a visited location opens offline, inert, with the badge", await page.evaluate(`(() => {
    const shown = document.querySelector("[data-optimistic-shell] > [data-optimistic-snapshot]")
    return Boolean(shown) && shown.inert && shown.textContent.includes("Page B") && !shown.querySelector("[phx-click]") &&
      !document.querySelector("[data-optimistic-offline-badge]").hidden
  })()`))
  await page.open(`${base}/never`)
  check("web-shell/FR-1958/S2 an unvisited location says it was not saved", await page.evaluate(`
    document.querySelector("[data-optimistic-shell]").children.length === 0 && !document.querySelector("[data-optimistic-unsaved]").hidden`))

  const again = await serve(server.port)
  await page.open(`${base}/a`)
  await page.evaluate(`bench.shellStored()`)
  await page.click("[data-optimistic-forget]")
  await page.until(`bench.cleared().then((left) => left.rows === 0 && !left.pages && !left.assets)`)
  check("web-shell/FR-1960/S2 sign-out wipes the cache", true)
  await again.stop()

  return timings
}

const bin = chromium()
if (!bin) {
  console.error("paint: no Chromium found; set CHROMIUM")
  process.exit(2)
}

const profile = fs.mkdtempSync(path.join(os.tmpdir(), "live-optimistic-bench-"))
const server = await serve(0)
let browser = null
let timings = {}
try {
  browser = await launch(bin, profile)
  const cdp = await Cdp.open(browser.url)
  timings = await run(await tab(cdp), `http://127.0.0.1:${server.port}`, server)
} catch (error) {
  check("the bench ran to its end", false, error.message)
} finally {
  if (browser) {
    const exited = new Promise((resolve) => browser.child.once("exit", resolve))
    browser.child.kill()
    await exited
  }
  await server.stop().catch(() => {})
  try { fs.rmSync(profile, { recursive: true, force: true, maxRetries: 5 }) } catch { console.error(`paint: ${profile} left behind`) }
}

for (const [name, target] of Object.entries(TARGETS)) {
  if (name in timings) { check(`${name} within ${target} ms`, timings[name] <= target, `${timings[name].toFixed(1)} ms`) }
}
for (const { id, ok, detail } of checks) { console.log(`${ok ? "ok  " : "FAIL"} ${id}${detail ? ` (${detail})` : ""}`) }
console.log(JSON.stringify({ chromium: bin, timings_ms: timings, targets_ms: TARGETS }))
process.exit(checks.every(({ ok }) => ok) && Object.keys(TARGETS).every((name) => name in timings) ? 0 : 1)
