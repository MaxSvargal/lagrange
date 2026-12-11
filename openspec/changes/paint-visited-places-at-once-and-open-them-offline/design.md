## Context

`live_optimistic` (`packages/live_optimistic`) is a hook and five attribute helpers: a press is drawn across its group at once and settled on the `{ok, value?}` reply (`assets/js/hook.js`, `assets/js/optimistic.js`). Navigation, back and forward, and a lost connection are LiveView's: a round trip and a mount before the screen changes, and a dead page offline. This change adds a shell around the live main view that caches what was rendered and paints it at once, a service worker for offline opens, and an outbox for offline presses. The server stays the only owner of state.

## Practices

- **Server as source of truth.** The client keeps rendered HTML and unsent presses, never records. A snapshot is a picture of the last render, painted inert and replaced by the live view; a queued press is drawn pending and settled only by its reply. A command that moves money, stock or debt is queued like any other and decided on replay; nothing is applied locally as truth.
- **Stale-while-revalidate.** A visited location paints its snapshot in the frame of the press (`web-shell/FR-1955`); the live view then replaces it. Assets are answered from the cache and refreshed in the background.
- **Idempotent commands.** A queued press carries `optimistic_key` (a random UUID); replay after a lost reply may repeat it, so the product keys its command with it (`platform/FR-126`, `platform/FR-140`).
- **Fail closed on refusal.** A refused, failed or orphaned replay restores the drawing and shows the reason; it is never retried silently. An unanswered in-flight press at reconnect is refused as today.
- **Least data cached.** Only the main view's HTML, the emptied app shell and static assets are stored, one scope at a time; sensitive content, passwords, CSRF tokens, scripts, ids and LiveView bindings are stripped (`web-shell/FR-1960`); images and API responses are not cached.

## Evidence

- `deps/phoenix_live_view/priv/static/phoenix_live_view.esm.js` 1.2.16: live links carry `data-phx-link` (`PHX_LIVE_LINK`); the click handler runs on `window` in the bubble phase; `historyRedirect` and `pushHistoryPatch` wrap navigation in `phx:page-loading-start`/`-stop`; `replaceMain` clones the outgoing main element with its attributes and replaces it after join; the popstate path calls `replaceMain` or `pushLinkPatch` without page-loading events; a disconnected socket makes a link a full page load (`browser.redirect`).
- Hooks mount only on a connected view, so the shell's code runs from `install()` at page load and reads the root layout's attributes, not a hook.
- RESHER's JavaScript entry point (its line 29) imports the hook from `live_optimistic/assets/js`; RESHER `app-shell/FR-047/S3` declines a press offline.
- `Gatehouse.PackageSurface`: a new public function with no caller outside the package is a surface row the baseline refuses; the API therefore adds attributes, an event name and one Plug, no function.

## Decisions

- D1. **API.** Root layout: `<div data-optimistic-shell data-optimistic-scope={user_id <> ":" <> tenant} data-optimistic-build={version}>` around `@inner_content`, optional `data-optimistic-prefetch`. Elements: `data-optimistic-record="tenant:T:kind:id"` (space-separated keys allowed), `data-optimistic-sensitive`, `data-optimistic-forget` (sign-out and tenant switch), notices `data-optimistic-offline-badge`, `data-optimistic-unsaved`, `data-optimistic-refusal`. Server: `push_event(socket, "live_optimistic:invalidate", %{records: keys})`. Endpoint: `plug LiveOptimistic.ServiceWorker`. JS: `install()` beside the `LiveOptimistic` hook. Press option `offline: "decline"`. ash_sdui's shell emits these attributes and the hook; nothing else.
- D2. **Snapshot key.** `SHA-256(scope) | build | path+query`. The scope is hashed in the browser (SubtleCrypto) so stored keys carry no raw ids. One scope is stored at a time: `localStorage["live_optimistic:scope"]` holds `digest|build`; a mismatch wipes IndexedDB, both caches and that key first (`web-shell/FR-1960`).
- D3. **Synchronous read.** Snapshots of the scope are loaded into a `Map` at `install()`; paint reads the map, storage is written behind. LRU at 50 by `at`.
- D4. **Paint.** The snapshot goes into a sibling `<div data-optimistic-snapshot inert>` after `[data-phx-main]`, and the shell gets `data-optimistic-painting`, which an injected rule `[data-optimistic-painting] [data-phx-main]{display:none}` hides; LiveView's DOM is never edited, and the clone `replaceMain` makes of the outgoing main carries no flag. The paint ends on `phx:page-loading-stop`, on a child-list or text mutation in the shell outside the snapshot, or after 5 s.
- D5. **Capture.** A `MutationObserver` on the shell, debounced 250 ms, clones the main view, strips it (D2's list), collects `data-optimistic-record` keys and stores it under the current location; nothing is captured while painting or offline.
- D6. **Offline shell.** After each capture, at most once per page view, the page stores `document` with the shell emptied and marked `data-optimistic-offline-shell` in Cache Storage `live-optimistic-pages` under `/live_optimistic/shell`, and posts the page's script, style, font and manifest URLs to the worker, which caches them in `live-optimistic-assets`. The worker answers a failed navigation with that shell; `install()` on such a page paints the location's snapshot or shows the unsaved notice. The worker is embedded in `LiveOptimistic.ServiceWorker` at compile time (`@external_resource`), so a product serves it without a build step.
- D7. **Outbox.** A module-level ordered list of `{token, hook, payload}`; `reconnected()` of any hook starts one replay that sends entries one by one with `pushEvent`/`pushEventTo` and awaits each. A queued token is left out of the reconnect refusal of in-flight presses. `beforeunload` asks while entries remain. The outbox lives in memory (Non-Goals).
- D8. **Refusal reason.** `%{ok: false, reason: text}` on any press (live or replayed) puts `reason` in the first `data-optimistic-refusal` element and shows it, the RESHER `app-shell/FR-047/S2` behaviour, now in the package.

## Enforcement

- `packages/live_optimistic/assets/js/snapshots.test.js` and `outbox.test.js` (`node --test`, run by `LiveOptimistic.JSTest` in the package suite) hold `web-shell/FR-1956`, `FR-1957`, `FR-1959` and `FR-1960/S1`.
- `packages/live_optimistic/test/live_optimistic/service_worker_test.exs` holds `web-shell/FR-1958/S3`; `test/live_optimistic_test.exs` the `:offline` attribute.
- `packages/live_optimistic/bench/paint.mjs` drives Chromium over CDP on a static harness and holds `web-shell/FR-1955`, `FR-1958/S1`, `S2`, `FR-1959` through the hook and `FR-1960/S2`, `S3` in a real browser, reporting the four timings. It runs under the `:benchmark` tier (`LAGRANGE_BENCHMARK=1`), through `test/live_optimistic/paint_bench_test.exs`.

## Reuse record

- LiveView's own `phx:page-loading-*` events, `data-phx-link` and `push_event`: reused for navigation and invalidation, no new channel.
- `phoenix_live_view`'s `LiveSocket` prefetch or cache: none exists in 1.2.16.
- `lagrange_web_kit` passkey JS tests (`packages/lagrange_web_kit/test/lagrange_web_kit/passkey_js_test.exs`): the node-test wrapper pattern, copied.
- `phoenix_test_playwright` (products' browser tier): not a dependency of any package and needs a product endpoint; the bench drives Chromium over CDP with Node's built-in `WebSocket` instead, no new dependency.
- Workbox, idb, localForage: rejected, the package has no JavaScript dependency and needs a few dozen lines of each.
- `platform/FR-126` outbox keys: the server side of `optimistic_key`, in the product.

## Measurement

Harness: `packages/live_optimistic/bench/harness.html` with the package's modules, a simulated server answering in 300 ms, Chromium headless with `--no-sandbox` (the loop host's AppArmor refuses user namespaces, as Playwright's default launch does), CDP mouse input. The harness stands in for LiveView's client, so the timings are this package's work plus the browser's, not LiveView's. Press to first paint is the time from the input event's timestamp to the next animation frame after the drawing changed; an offline open is navigation start to the frame after the snapshot paint.

A one-frame target (17 ms) failed once in six runs (press 18.6 ms) on the loaded loop host: the time includes input dispatch and the vsync phase, so the target is the next frame with that slack, two frames.

| Measure | Expectation | MEASURED (Chromium 1248 headless, loop host 178, 2026-12-11, 6 runs, min to max) |
|---|---|---|
| Press (pick) | ≤ 33 ms | 4.8 to 19.5 ms |
| Visited navigation | ≤ 33 ms | 3.6 to 20.0 ms |
| Back to a visited location | ≤ 33 ms | 6.1 to 25.6 ms |
| Offline open | ≤ 500 ms | 94.7 to 218.4 ms |

## Risks

- A snapshot may be stale for the moment before the live view replaces it, and offline until reconnect; the badge says the page is offline.
- A queued press whose element was destroyed by a remount on reconnect is refused, not resent: fail closed, the person presses again.
- A product that forgets `data-optimistic-sensitive` on a field stores it per scope until the next wipe; `data-optimistic-sensitive` is named in the usage rules and ash_sdui will emit it for AshCloak attributes.
- Cache Storage, IndexedDB and SubtleCrypto need a secure context; on plain http other than localhost the shell caches nothing and the page behaves as today.
- The popstate patch path has no page-loading event; an attribute-only patch ends its paint on the 5 s guard.

## Forward review

### Related changes

- RESHER `195-make-controls-web-native-first` (`app-shell/FR-047`): its follow-up adopts the shell and amends `FR-047/S3` for the outbox.
- ash_sdui follow-up lane: emits D1's attributes from its shell.

### Options

Two-way door: without `data-optimistic-shell` nothing new runs.

### Load and time budget

Per page: one SHA-256 of the scope, one IndexedDB read of at most 50 rows at `install()`, one write per settled change (debounced 250 ms), one Cache Storage write per page view. Per navigation: one map lookup and one `innerHTML` of a stored snapshot. Server: one dead render per prefetched link, only with `data-optimistic-prefetch`.

### Complexity

Four small modules (`snapshots.js`, `outbox.js`, `shell.js`, `sw.js`), each one job; the hook gains a queue path beside its push path; one Plug.

### Resource bounds

At most 50 snapshots per origin and one scope; one stored shell; static assets of the current build; the outbox in memory, emptied on reconnect or reload.

### Recursion and re-entry

One replay runs at a time (`replay()` returns the running one); a paint ends any paint before it; capture is debounced.

### Failure and degraded mode

Storage, SubtleCrypto or a worker unavailable, or no secure context: `install()` returns null and the page behaves as today. A failed write leaves the live page untouched. A paint that never ends is cleared after 5 s. A failed replay restores and tells the person (fail closed).

### Security and tenancy

One scope stored at a time, keyed by the scope's digest and checked again on every write; another tenant's rows are wiped before any read and filtered by key prefix after (`web-shell/FR-1960/S1`). Snapshots and the shell hold no sensitive content, password, CSRF token, script, id or LiveView binding. Painted snapshots are inert. The worker answers same-origin GETs only and caches no API response or image.

### Public interface

The attributes and event of D1, `install()`, the `:offline` option, `optimistic_key` in a queued press's payload, `reason` in a refusal reply, `LiveOptimistic.ServiceWorker` at `/live_optimistic_sw.js`.

### Observability

A `live_optimistic:paint` performance mark per paint; `data-optimistic-painting` on the shell and `data-optimistic-queued` on a queued control; the bench's timings.

### Second and third step

RESHER adopts the shell and amends `app-shell/FR-047/S3`; ash_sdui emits D1's attributes and marks AshCloak attributes sensitive; a persisted outbox if reloads with queued presses prove common.
