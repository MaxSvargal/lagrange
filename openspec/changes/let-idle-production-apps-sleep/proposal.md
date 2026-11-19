## Why

Every production environment on a paid account is `:always_running`
(`packages/lagrange_hosting/lib/lagrange/hosting/changes/derive_availability.ex:12`, `:63`),
so it holds its memory whether anyone visits or not. On the Axonn production host 12
such apps reserve about 3.3 GB of a 5.4 GB sandbox budget while most see few visits,
so the host runs out of room for new starts long before it runs out of traffic. The
owner asked to let those apps sleep after an hour without visitors. The way the
rest of the industry does it, and the way that keeps what a paying user was promised,
is an opt-in sleep that wakes fast and shows the last page instantly while it wakes.

## What Changes

- **Paid production stays warm by default; the owner of an environment may choose
  "sleep when idle".** A paid production environment whose owner chose it becomes
  `:on_demand` with a 3600 s idle timeout, and the plan counts it as a sleeping
  app. The default for everyone else is unchanged.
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
- `tenancy/FR-012` gains the scenario that a paid owner's choice to sleep is
  honoured.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `hosting`: adds `sandbox/FR-329` (opt-in sleep for paid production),
  `sandbox/FR-330` (the snapshot a sleeping site keeps), `sandbox/FR-331`
  (serving it while waking), `sandbox/FR-332` (a held wake request) and
  `sandbox/FR-333` (wake time measured).
- `tenancy`: `tenancy/FR-012` keeps "a paid production environment is always
  running" as the default and adds the owner's opt-out.

## Non-Goals

- **Sleeping every paid production app by default.** Weighed in design.md (D1) and
  not recommended; it is the owner's decision (tasks.md 1.1).
- **Sleeping paid apps under host memory pressure.** Weighed in design.md (D2) as
  the alternative; not built here.
- **Prices.** How much cheaper a sleeping app is, or how many a plan includes, is
  the owner's decision (tasks.md 1.2); this change counts sleeping apps apart so a
  plan can price them.
- **Personalised pages in the snapshot.** Only what an anonymous visitor sees is
  captured; a visitor carrying cookies gets the waiting page.
- **Proxying through the platform.** The platform still never forwards a request
  body to a sandbox and is never on the warm path.
- **A faster start.** The wake path is measured here; making it faster is a later
  change chosen from those numbers.

## Impact

- `lagrange_hosting`: `Lagrange.Hosting.Changes.DeriveAvailability`,
  `Lagrange.Hosting.Environment` (an owner-set `sleep_when_idle`),
  `Lagrange.Hosting.Workers.IdleSandboxSweepWorker` (capture before stop),
  `Lagrange.Hosting.Web.ColdStart` (snapshot, hold), a new
  `Lagrange.Hosting.Routing.PageSnapshot` resource beside `CrawlerFile`,
  `Lagrange.Hosting.Telemetry` (a wake event), a migration.
- `lagrange_host`: the wake p50/p95 line in host status.
- Axonn: its environment settings forward the new choice
  (Axonn: apps/axonn/lib/axonn/studio/environments.ex line 124); its own
  `sandbox/FR-273/S1` and `sandbox/FR-277/S3` need the matching amendment in
  Axonn's tree (tasks.md 6.2).

## Consumers

- Axonn: `apps/axonn/lib/axonn/studio/environments.ex`, which sets an environment's
  purpose and idle timeout today and gains the sleep choice.
- Any product that registers the hosting extension: it gets the cold-start plug
  through `endpoint_plugs/0` (`web-shell/FR-433`) and with it the snapshot and the
  held wake, with no code of its own.

Cost: one attribute and one update action on `Lagrange.Hosting.Environment`, one
resource (`PageSnapshot`), one telemetry event, two config keys
(`hold_ms`, `snapshot_max_bytes`) under `Lagrange.Hosting.Web.ColdStart`.
Escape hatch: `hold_ms: 0` and `snapshot_max_bytes: 0` turn the hold and the
snapshot off, leaving today's waiting page; an environment that never chooses
sleep is untouched.
