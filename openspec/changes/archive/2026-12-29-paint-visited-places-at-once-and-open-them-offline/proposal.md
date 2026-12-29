## Why

The owner, 2026-12-11: the interface must have no LiveView lag; every element reacts at once, with no network wait; `live_optimistic` carries a client cache with invalidation, instant moves to places already visited, and offline out of the box.

`live_optimistic` today draws a press at once and settles it on the server's reply (`packages/live_optimistic/assets/js/hook.js`, `press/1` and `settle/3`; RESHER `app-shell/FR-047`, `openspec/changes/195-make-controls-web-native-first/specs/app-shell/spec.md` in RESHER). It does nothing for navigation: a live link waits a round trip and a mount before anything changes, back and forward wait the same, and a lost connection leaves a blank or frozen page. Its README (`packages/live_optimistic/README.md:3`) said "no client store, no sync engine". Offline, a press is declined (`app-shell/FR-047/S3`) and the person's intent is lost.

Specs read first: `platform/FR-020` (a live view keeps rows by folding notifications) and `platform/FR-120` (PubSub refreshes views and nothing else subscribes) bound where invalidation may come from: a live view's own subscription. `platform/FR-131/S2` names `live_optimistic` as a framework package. `platform/FR-126` and `platform/FR-140` (outbox keys unique per tenant) are where a product dedupes a replayed command. `web-shell/FR-444` (the kit draws and words nothing) holds here too: every notice is the product's element. No requirement covers a client snapshot cache, a service worker or a client outbox.

## What Changes

- **`web-shell/FR-1955`: a live link and back or forward paint at once.** A pressed live link is marked `aria-busy` in the frame of the press; a location visited before paints its snapshot in that frame, inert, until the live view replaces it.
- **`web-shell/FR-1956`: visited locations are cached per scope and build.** Inside an element marked `data-optimistic-shell`, the rendered main view of each visited location is kept in IndexedDB under the scope digest, the build and the path; `data-optimistic-prefetch` fetches a hovered link's snapshot.
- **`web-shell/FR-1957`: the server invalidates snapshots by record.** A live view pushes `live_optimistic:invalidate` with record keys from its own PubSub handler; snapshots naming one are dropped; a new build drops all.
- **`web-shell/FR-1958`: offline, visited locations open read-only.** `LiveOptimistic.ServiceWorker` serves a service worker that keeps the app shell and its scripts, styles and fonts; offline, a navigation opens the shell, paints the location's snapshot inert, and shows the product's offline badge, or its unsaved notice when the location was never visited.
- **`web-shell/FR-1959`: an offline press is queued and replayed in order.** Under a shell, a press made while disconnected is drawn pending, carries an idempotency key, and is sent in press order on reconnect; a refusal restores and shows the server's reason. `offline: "decline"` keeps today's decline for a control.
- **`web-shell/FR-1960`: the cache holds the least data and one scope.** A scope or build change, an empty scope and a press on `data-optimistic-forget` wipe snapshots, the shell and the assets; `data-optimistic-sensitive` content, passwords, CSRF tokens, ids and LiveView bindings are never stored.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `web-shell`: adds `web-shell/FR-1955` to `web-shell/FR-1960`.

## Non-Goals

- A client data store, a sync engine or local writes: the client keeps rendered HTML and unsent presses, never records. A queued press that moves money, stock or debt is a command the server decides on replay, never applied locally as truth.
- Persisting the outbox across a reload: a reload with queued presses is warned against (`beforeunload`); a reloaded page starts with an empty outbox.
- Server-side deduplication of a replayed command: the product reads `optimistic_key` and keys its command (`platform/FR-126`).
- Product wording and styling of the badge and notices (`web-shell/FR-444`).
- Mapping a product's PubSub topics to record keys: the product's live view does it in its `handle_info`.
- RESHER's `app-shell/FR-047/S3` (decline offline) and ash_sdui's shell: their follow-up lanes adopt the shell.

## Metric

- Press to first paint for a press, a visited navigation, back and an offline open, measured by `packages/live_optimistic/bench/paint.mjs` in Chromium against a server answering in 300 ms. Targets: press, visited navigation and back by the next frame after input dispatch, at most two 60 Hz frames (33 ms); offline open within 500 ms of navigation start. Falsified by a run over a target. Without the change a visited navigation paints after the server's answer (300 ms in the bench).

## Impact

- `packages/live_optimistic/assets/js/`: `shell.js`, `snapshots.js`, `outbox.js`, `sw.js` (new); `hook.js`, `index.js` (changed).
- `packages/live_optimistic/lib/live_optimistic.ex` (`:offline` option), `lib/live_optimistic/service_worker.ex` (new).
- `packages/live_optimistic/bench/` (new), tests under `packages/live_optimistic/test/` and `assets/js/*.test.js`.
- README, usage rules, CHANGELOG. No resource, migration or other package changes.

## Consumers

- RESHER: `assets/js/app.js` registers the hook and `lib/resher_web/components/press.ex` spreads its attributes (`app-shell/FR-047`); it adds the shell to its root layout and maps its `tenant:T:kind:id` topics to record keys.
- Axonn: calls `LiveOptimistic.pick/4` today (canary class `product` in `Gatehouse.PackageSurface`).
- Generic: ash_sdui's shell emits the same attributes for any Ash product; nothing names a product.
  Cost: one IndexedDB database and two Cache Storage caches per origin, wiped per scope; one service worker registration.
  Escape hatch: leave out `data-optimistic-shell` and the page behaves as today; `offline: "decline"` per control.
