## Why

Every production environment on a paid account is `:always_running`
(`packages/lagrange_hosting/lib/lagrange/hosting/changes/derive_availability.ex:12`, `:63`),
so it holds its memory whether anyone visits or not. On the Axonn production host 12
such apps reserve about 3.3 GB of a 5.4 GB sandbox budget while most see few visits,
so the host runs out of room for new starts long before it runs out of traffic. The owner decided on 2026-11-19 (tasks.md 1.1) that active users displace
inactive ones: when a start needs memory, idle apps are stopped to make
room, previews first and then idle production apps from the lowest plan
up, and a stopped app wakes on its next visit. The snapshot and the held
wake make that wake cheap for a visitor and remain follow-up work here.

## What Changes

- **Idle production apps give way to a start under memory pressure.**
  After idle previews (`sandbox/FR-325`), a start short of memory stops
  always-running sandboxes idle for an hour, the lowest plan first and the
  least recently visited first within a plan. It is on by default; an
  operator turns it off per gateway at runtime, and
  `LAGRANGE_EVICT_PRODUCTION_UNDER_PRESSURE=false` turns the default off.
  The environment stays always-running: boot recovery leaves an evicted
  app stopped and its next request starts it.
- **The last static snapshot is served at once while a site wakes.** When the idle
  sweep is about to stop a sandbox, the platform captures the site's public pages
  (the home page and the same-site pages it links to, with their stylesheets and
  images, within a byte bound). A visitor of a sleeping site gets that snapshot
  immediately, marked as a snapshot, while the start runs; the page swaps to the
  live site when it answers, and a form submitted on the snapshot is held until
  the live site can take it.
- **A wake holds a request briefly before answering "starting".** A request for a
  sleeping site waits up to a bounded few seconds for the start, then gets a
  redirect to itself once the site answers, or the snapshot or the waiting page
  if it does not.
- **Wake time is measured.** Every wake emits its duration from the first request
  to the application answering, and the host status reports p50 and p95.
- `tenancy/FR-012` says a paid production environment is always-running but
  may be stopped while idle to make room, and its S3 says so.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `hosting`: adds `sandbox/FR-329` (idle production stopped under memory
  pressure, lowest plan first), `sandbox/FR-334` (an evicted app stays
  stopped through recovery and wakes on request), `sandbox/FR-335` (the
  operator's runtime switch per gateway),
  `sandbox/FR-330` (the snapshot a sleeping site keeps), `sandbox/FR-331`
  (serving it while waking), `sandbox/FR-332` (a held wake request) and
  `sandbox/FR-333` (wake time measured).
- `tenancy`: `tenancy/FR-012` keeps "a paid production environment is always
  running" and adds that it may be stopped under pressure.

## Non-Goals

- **An owner's opt-in "sleep when idle".** The first draft's recommendation
  (design.md D3); superseded by the owner's decision for pressure eviction
  (tasks.md 1.1). A paid production app is never stopped while the host has
  room.
- **Sleeping every paid production app after an hour regardless of room**
  (design.md D1).
- **Prices.** Whether an evictable app costs less is the owner's decision
  (tasks.md 1.2).
- **Personalised pages in the snapshot.** Only what an anonymous visitor sees is
  captured; a visitor carrying cookies gets the waiting page.
- **Proxying through the platform.** The platform still never forwards a request
  body to a sandbox and is never on the warm path.
- **A faster start.** The wake path is measured here; making it faster is a later
  change chosen from those numbers.

## Impact

- `lagrange_hosting`: `Lagrange.Hosting.Beam.Eviction` (production tier),
  `Lagrange.Hosting.Beam.Gateway` (`evict_production`,
  `set_production_eviction`), `Lagrange.Hosting.BootRecovery`,
  `Lagrange.Hosting.Lifecycle` (no notification on an eviction), the hosting
  extension's `evict_production_under_pressure` config key, a migration; for
  the follow-up, `IdleSandboxSweepWorker` (capture before stop),
  `Lagrange.Hosting.Web.ColdStart` (snapshot, hold), a new
  `Lagrange.Hosting.Routing.PageSnapshot` resource and a wake telemetry event.
- `lagrange_host`: the wake p50/p95 line in host status.
- Axonn admin: the gateway page gets the production-eviction switch
  (Axonn: apps/axonn_admin/lib/axonn_admin_web/product/gateway_live.ex); its
  own `sandbox/FR-273/S1` needs the matching amendment in Axonn's tree
  (tasks.md 6.2).

## Consumers

- Axonn admin: `apps/axonn_admin/lib/axonn_admin_web/product/gateway_live.ex`
  calls `Lagrange.Hosting.set_production_eviction/3` as the signed-in
  operator.
- Any product that registers the hosting extension: it gets the cold-start plug
  through `endpoint_plugs/0` (`web-shell/FR-433`) and, with the follow-up, the
  snapshot and the held wake, with no code of its own.

Cost: one nullable attribute and one operator update action on
`Lagrange.Hosting.Beam.Gateway`, one config key
(`evict_production_under_pressure`, env `LAGRANGE_EVICT_PRODUCTION_UNDER_PRESSURE`,
default true), two windows under `Lagrange.Hosting.Beam.Eviction`
(`evict_idle_ms`, `evict_production_idle_ms`). Follow-up: one resource
(`PageSnapshot`), one telemetry event, `hold_ms` and `snapshot_max_bytes`.
Escape hatch: the gateway switch off, or the env var `false`, keeps every
always-running app up; previews are still evicted.
