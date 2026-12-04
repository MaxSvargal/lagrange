## Why

Axonn's `run-simple-projects-on-the-platform` (task 3.2,
`axonn@cab56c288:openspec/changes/run-simple-projects-on-the-platform/tasks.md:304`) publishes a
designed site that has no server code as files, with no sandbox behind
it. It moved this part out of its closed draft
`publish-designed-sites-directly` because the artifact, the deploy and
the edge route are hosting's. Today every environment's artifact is a
release that a sandbox runs (`Lagrange.Hosting.Artifact` has no kind),
and every hostname routes to a sandbox or to the catch-all that starts
one. A static site therefore costs a running container, a cold start on
its first request, and a pool slot, for pages that could be files.

The edge already serves files for the loop host's own site
(`serve-static.caddy.j2`), but it sends no `Cache-Control`, so every
visit re-downloads every asset.

## What Changes

- **An artifact has a kind (`sandbox/FR-1568`).** `Lagrange.Hosting.Artifact`
  gains `kind: :release | :files`, `:release` by default. A `:files`
  artifact is the file set of one workspace commit, immutable like any
  artifact. Deploying, promoting and rolling back a `:files` artifact
  pins it to the environment and starts, wakes or keeps no sandbox.
  Promotion serves the same bytes; rollback re-pins the previous files.
- **The edge serves a static environment from its file root
  (`routing/FR-063`).** The Caddy reconciler writes, for an environment
  whose pinned artifact is `:files`, a route to a file root named for
  the environment (never the artifact). A deploy swaps the root's
  target in one rename, so no response mixes two artifacts. Its
  hostnames are served whether or not a sandbox exists and never reach
  the catch-all. A missing path answers 404 with the site's
  `404.html` when it has one. Content-hashed paths are sent with
  `Cache-Control: public, max-age=31536000, immutable`; pages and any
  other file with `no-cache`.

## Non-Goals

- Building the file set from a design: Axonn's.
- Server code, forms or actions on a static site: the request seam
  (`take-tenant-site-requests-through-a-product-seam`) and site actions
  (`let-a-product-add-site-actions-hooks-and-events`).
- A CDN in front of the edge.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `hosting`: `sandbox/FR-1568`, `routing/FR-063`.

## Consumers

- Axonn: `openspec/changes/run-simple-projects-on-the-platform/tasks.md` 3.2 publishes simple
  sites as `:files` artifacts; it cited `sandbox/FR-302` and
  `routing/FR-1002` from its closed draft, which become these ids.
- Reelsberry: none today.

Cost: one attribute and migration, one deploy branch, one reconciler
route kind, one swap.
Escape hatch: every artifact without `kind` is `:release` and deploys
as today.

## Impact

- `lagrange_hosting`: `Artifact` (attribute, migration), the deployment
  worker's phases, `Routing.CaddyReconciler`, a file-root writer under
  the hosting data directory.
- `lagrange_host`: the edge's Caddy reads the file roots directory.

## Evidence

Read on Lagrange 46282fbd4c and Axonn `axonn-specs-1203`, 2026-12-03.

| What | Where |
|---|---|
| Task 3.2 and its reading 2.11 (no Cache-Control) | Axonn `openspec/changes/run-simple-projects-on-the-platform/tasks.md` |
| The closed draft's requirement text, `sandbox/FR-302` and `routing/FR-1002` | Axonn `3051456cf^:openspec/changes/publish-designed-sites-directly/specs/` |
| Artifact attributes, no kind | `packages/lagrange_hosting/lib/lagrange/hosting/artifact.ex:48` |
| Deploy walks one phase list | `packages/lagrange_hosting/lib/lagrange/hosting/workers/deployment_worker.ex:144` |
| Edge routes and the catch-all | `packages/lagrange_hosting/lib/lagrange/hosting/routing/caddy_reconciler.ex:23` |
| A file server with no cache header | `packages/lagrange_host/priv/ansible/roles/loop_host/templates/serve-static.caddy.j2:10` |
