## Why

Axonn's `run-simple-projects-on-the-platform` (task 3.4,
`axonn@cab56c288:openspec/changes/run-simple-projects-on-the-platform/tasks.md:309`) serves a simple
project's dynamic requests (a form post, a list page) in the platform's
own BEAM, through an interpreter Axonn plugs in. The platform has to own
what only it can do correctly (Axonn design D21, rule 1): find the
tenant from `Host`, refuse forged posts, rate-limit and de-duplicate,
bound each request's memory, time and concurrency per tenant, and hand
the product handles that reach one tenant and no other. Today hosting
proxies every tenant hostname to a sandbox; there is no in-BEAM path
and no seam a product can plug into.

## What Changes

- **The seam (`routing/FR-064`).** `Lagrange.Hosting.Site` is a plug the
  edge routes a dynamic environment's `/_site/` paths to. It resolves
  the environment from `Host`, refuses an unsafe method whose `Origin`
  is not the site's or whose `Sec-Fetch-Site` is `cross-site`, applies a
  per-tenant rate limit, replays the stored answer for a repeated
  `Idempotency-Key`, and calls the product's handler, a module
  implementing `Lagrange.Hosting.SiteHandler` (`version/0`, `call/2`).
- **Per-tenant limits (`routing/FR-065`).** Each request runs in its own
  process with `max_heap_size` of 1,000,000 words and a 2 s timeout. A
  tenant runs at most 8 requests at once; the next waits up to 1 s and
  then answers 429 with `Retry-After`. Numbers are config with these
  defaults. A killed request answers 503 and is logged with the tenant.
- **Scoped handles, a suite and a version (`routing/FR-066`).** The
  handler receives `%Lagrange.Hosting.Site.Handles{}`: a repo for the
  environment's database (`sandbox/FR-1570`'s row role), a job inserter,
  a storage presigner for the tenant's prefix, and the clock. None can
  reach another tenant. `Lagrange.Hosting.SiteHandler.Suite` is a
  contract suite a product runs over its handler; `version/0` returns
  the seam version the handler targets, and the seam serves the current
  and the previous version for one window.

## Non-Goals

- The handler: Axonn's interpreter.
- Site actions, inbound hooks and events:
  `let-a-product-add-site-actions-hooks-and-events`.
- Honeypot and Turnstile: they are form policy, the product's.
- The response cache and the job drainer (`keep-the-core-compact` 4.8).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `hosting`: `routing/FR-064`, `routing/FR-065`, `routing/FR-066`.

## Consumers

- Axonn: `apps/axonn_sites/lib/axonn/sites/plug.ex` mounts its interpreter
  as the `SiteHandler` and runs the suite
  in its tests.
- Reelsberry: none today.

Cost: one plug, one behaviour, one handles struct, one limiter, one
suite.
Escape hatch: an environment with no handler configured is served as
today (static files or a sandbox).

## Impact

- `lagrange_hosting`: `Lagrange.Hosting.Site`, `SiteHandler`,
  `Site.Handles`, `Site.Limiter`, `SiteHandler.Suite`, the reconciler's
  route for `/_site/`.

## Evidence

Read on Lagrange 46282fbd4c and Axonn `axonn-specs-1203`, 2026-12-03.

| What | Where |
|---|---|
| Task 3.4 | `axonn@cab56c288:openspec/changes/run-simple-projects-on-the-platform/tasks.md:309` |
| What Lagrange owns: tenant from Host, origin checks, rate limits, idempotency | `axonn@cab56c288:openspec/changes/run-simple-projects-on-the-platform/design.md:234` (D7) |
| Per-request heap, 2 s, 8 at once, 1 s wait then 429; Origin and Sec-Fetch-Site | `axonn@cab56c288:openspec/changes/run-simple-projects-on-the-platform/design.md:439` (D11) |
| Rules 4, 5, 11: scoped handles, contract suite, version | `axonn@cab56c288:openspec/changes/run-simple-projects-on-the-platform/design.md:673` (D21) |
| The extension behaviour has no `version/0` | `packages/lagrange_resource/lib/lagrange/extension.ex:29` |
| One supervisor per extension (approved) | `openspec/changes/archive/2026-12-29-supervise-each-extension-apart/specs/platform/spec.md:3` (`platform/FR-339`) |
