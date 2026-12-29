## Why

Axonn's `run-simple-projects-on-the-platform` (task 3.7,
`axonn@cab56c288:openspec/changes/run-simple-projects-on-the-platform/tasks.md:312`) needs three
more extension points behind the tenant request seam: site actions (a
form's "add to CRM" or "send to a messenger", run with the owner's
connection), inbound hooks (a provider calls the site back), and events
out (a write's `on` effects leave the project). Axonn's design D21 asks
each point for a contract suite, a version with a deprecation window,
and its own supervision tree, so a failing contribution restarts alone
(rules 5, 10, 11). Lagrange has none of the three; a product would have
to write them into its handler, once per product.

## What Changes

- **Site actions (`routing/FR-067`).** `Lagrange.Hosting.SiteAction` is
  a behaviour (`name/0`, `version/0`, `run/3`) an extension contributes.
  `Lagrange.Hosting.Site.Actions.run(handles, name, params)` finds the
  action, gives it the project organization's default connection for
  its direction (secrets decrypted only inside the call) and the
  tenant's handles, and records the exchange through the kernel's
  masked log.
- **Inbound hooks (`routing/FR-068`).** `POST /_site/hooks/<receiver>` on
  a tenant hostname goes to a contributed `Lagrange.Hosting.SiteHook`.
  It must `verify/2` the call (signature or a fetch of the object from
  the provider) before `handle/2` runs; a call that fails verification
  answers 401 and never reaches `handle/2`. A body is never trusted.
- **Events out (`routing/FR-069`).** `Lagrange.Hosting.SiteEvent` is a
  sink behaviour (`kind/0`, `version/0`, `deliver/2`). The platform
  dispatches each event a site emits to the sinks of its kind, retries a
  failed delivery with backoff, and records the outcome per event.
- **Each point is versioned, tested and supervised apart
  (`routing/FR-070`).** Each behaviour has `version/0`; the platform
  serves the current and the previous version for one window. Each ships
  a contract suite a contributing product runs. Each contribution runs
  under its extension's own supervisor (`platform/FR-339`), so one that
  crashes repeatedly is restarted alone and the others keep serving.

## Non-Goals

- Draining a project's `oban_jobs` across databases (`keep-the-core-compact`
  4.8). The event point is what that drainer calls.
- Any concrete action, hook or sink: products and integration packages.
- The request checks: `routing/FR-064`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `hosting`: `routing/FR-067` to `routing/FR-070`.

## Consumers

- Axonn: `apps/axonn_sites/lib/axonn/sites/render.ex`; its catalogue actions, its payment and form hooks, and its `on`
  effects become contributions; its interpreter calls the three entry
  points.
- `lagrange_payments`: its webhook receiver can be offered as a
  `SiteHook` for managed projects.

Cost: three behaviours, three dispatchers, three suites.
Escape hatch: a product contributes nothing and nothing changes.

## Impact

- `lagrange_hosting`: `SiteAction`, `SiteHook`, `SiteEvent`, their
  dispatchers and suites, the `/_site/hooks/` route on the seam, an
  `site_event_outcomes` table in the environment store.

## Evidence

Read on Lagrange 46282fbd4c and Axonn `axonn-specs-1203`, 2026-12-03.

| What | Where |
|---|---|
| Task 3.7 | `axonn@cab56c288:openspec/changes/run-simple-projects-on-the-platform/tasks.md:312` |
| Actions with the owner's connection, hooks on the platform path, events drained | `axonn@cab56c288:openspec/changes/run-simple-projects-on-the-platform/design.md:376` (D9) |
| A hook is never trusted by its body | same, D9 |
| Rules 5, 10, 11 | `axonn@cab56c288:openspec/changes/run-simple-projects-on-the-platform/design.md:673` (D21) |
| Per-extension supervisor (approved) | `platform/FR-339`, `openspec/changes/archive/2026-12-29-supervise-each-extension-apart/specs/platform/spec.md:3` |
| Connections and masked exchange log | `packages/lagrange_kernel/lib/lagrange/integrations/connection.ex`, `packages/lagrange_kernel/lib/lagrange/integrations/exchange_log.ex:1` |
| The extension behaviour today | `packages/lagrange_resource/lib/lagrange/extension.ex:29` |
