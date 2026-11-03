// Opens a page in headless Chromium and prints, as JSON, what its
// `window.outcome` promise resolves to.
// Usage: node evaluate_in_chromium.mjs <chromium> <page.html> <profile dir>
import { spawn } from "node:child_process"
import { pathToFileURL } from "node:url"

const [chromium, page, profile] = process.argv.slice(2)

const browser = spawn(chromium, [
  "--headless",
  "--remote-debugging-port=0",
  `--user-data-dir=${profile}`,
  "--window-size=800,600",
  "--no-first-run",
  "about:blank",
])

const endpoint = await new Promise((resolve, reject) => {
  let seen = ""
  browser.stderr.on("data", (chunk) => {
    seen += chunk
    const found = seen.match(/DevTools listening on (ws:\/\/[^\s]+)/)
    if (found) resolve(new URL(found[1]))
  })
  browser.on("exit", (code) => reject(new Error(`chromium exited ${code}: ${seen}`)))
})

try {
  const targets = await (await fetch(`http://${endpoint.host}/json/list`)).json()
  const socket = new WebSocket(targets.find((t) => t.type === "page").webSocketDebuggerUrl)
  await new Promise((resolve) => socket.addEventListener("open", resolve, { once: true }))

  let id = 0
  const pending = new Map()
  const events = new Map()
  socket.addEventListener("message", ({ data }) => {
    const message = JSON.parse(data)
    if (message.id) pending.get(message.id)(message)
    else events.get(message.method)?.(message.params)
  })
  const send = (method, params = {}) =>
    new Promise((resolve) => {
      pending.set(++id, resolve)
      socket.send(JSON.stringify({ id, method, params }))
    })

  await send("Page.enable")
  const loaded = new Promise((resolve) => events.set("Page.loadEventFired", resolve))
  await send("Page.navigate", { url: pathToFileURL(page).href })
  await loaded

  const { result } = await send("Runtime.evaluate", {
    expression: "window.outcome",
    awaitPromise: true,
    returnByValue: true,
  })
  if (result.exceptionDetails) throw new Error(JSON.stringify(result.exceptionDetails))
  process.stdout.write(JSON.stringify(result.result.value))
} finally {
  browser.kill()
}
