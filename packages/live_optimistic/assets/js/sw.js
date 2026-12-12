// live_optimistic's service worker (web-shell/FR-1958): keeps the scripts,
// styles, fonts and manifests the page lists, answers them from the cache
// while refreshing them, and answers a navigation the network cannot answer
// with the app shell the page stored. Nothing else is cached.
const PAGES = "live-optimistic-pages"
const ASSETS = "live-optimistic-assets"
const SHELL_URL = "/live_optimistic/shell"
const KINDS = ["script", "style", "font", "manifest"]

const sameOrigin = (url) => new URL(url, self.location.href).origin === self.location.origin

self.addEventListener("install", () => self.skipWaiting())
self.addEventListener("activate", (event) => event.waitUntil(self.clients.claim()))

self.addEventListener("message", (event) => {
  const { type, urls } = event.data || {}
  if (type === "precache" && Array.isArray(urls)) { event.waitUntil(precache(urls.filter(sameOrigin))) }
})

self.addEventListener("fetch", (event) => {
  const { request } = event
  if (request.method !== "GET" || !sameOrigin(request.url)) { return }
  if (request.mode === "navigate") {
    event.respondWith(fetch(request).catch(() => storedShell()))
  } else if (KINDS.includes(request.destination)) {
    event.respondWith(fromCache(event, request))
  }
})

async function storedShell() {
  const cache = await caches.open(PAGES)
  return (await cache.match(SHELL_URL)) || Response.error()
}

async function fromCache(event, request) {
  const cache = await caches.open(ASSETS)
  const hit = await cache.match(request)
  const fresh = fetch(request).then((response) => {
    if (response.ok) { cache.put(request, response.clone()) }
    return response
  })
  if (!hit) { return fresh }
  event.waitUntil(fresh.catch(() => {}))
  return hit
}

async function precache(urls) {
  const cache = await caches.open(ASSETS)
  await Promise.all(urls.map(async (url) => {
    if (await cache.match(url)) { return }
    const response = await fetch(url).catch(() => null)
    if (response?.ok) { await cache.put(url, response) }
  }))
}
