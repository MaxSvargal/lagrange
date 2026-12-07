## Why

(Evidence: `## Evidence` below; code in `packages/lagrange_hosting/lib/lagrange/hosting/`.)

The owner, 2026-12-06 (translated): "I agree with all the proposals, take them all into specs and implementation." The proposal was that nothing sweeps the tenant workspaces that fill the production host's disk.

Measured on production host 130 on 2026-12-06 (read only): the disk is 119G with 1.7G free. A tenant workspace is about 950M: `.slots/a` 348M, `.slots/b` 413M, root `_build` 140M and `deps` 40M. One tenant holds 126 workspaces (11G), and 48 of them have not been touched in 7 or more days. Nothing sweeps them: `Lagrange.Hosting.ReapStorage` reconciles databases and roles only, `IdleSandboxSweepWorker` stops a sandbox and frees no disk, and `Lagrange.Hosting.Destroy` never removes a workspace directory.

Most of those bytes are rebuildable. A slot that does not serve holds a build nothing runs; a workspace nobody has opened in a week holds a root `_build` the next start recompiles from `deps` and sources. A project the user deleted (`Lagrange.Hosting.Project.deleted_at`) keeps its whole workspace for ever.

## What Changes

- **A scheduled sweep (`sandbox/FR-1587`).** A worker drops the rebuildable parts of a workspace:
  - the non-serving slot's `_build` once the switch to the serving slot is older than `non_serving_build_days`; its `_release` stays, so a rollback to that slot stays instant;
  - the root `_build` of a workspace whose project has been idle for `idle_build_days`.
- **A deleted project's workspace goes after a grace period (`sandbox/FR-1588`).** The whole workspace directory of a project whose `deleted_at` is older than `deleted_grace_days` is removed, the way `ReapStorage` waits before it drops a store.
- **The sweep never costs a user anything (`sandbox/FR-1589`).** It never removes a live project's sources, `.git`, data, or `_release`; it skips a workspace a publish or a start holds; its defaults live in config; every pass logs the paths it freed and the bytes.

## Non-Goals

- What a new slot is seeded with (`seed-a-release-slot-with-its-own-build`).
- A reflink filesystem for tenant workspaces (a parallel draft).
- Stopping idle sandboxes (`IdleSandboxSweepWorker`) and dropping orphaned stores (`ReapStorage`).
- Archived projects: archiving takes a project out of the studio's lists and deletes nothing; only the rebuildable `_build` of an idle one is swept.
- The loop host's workspaces (`keep-a-hosts-workspace-under-a-ceiling`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `hosting`: adds `sandbox/FR-1587`, `sandbox/FR-1588` and `sandbox/FR-1589`.

## Impact

- `packages/lagrange_hosting`: a new worker `Lagrange.Hosting.Workers.WorkspaceSweepWorker`, its `Config` keys, a registration in the hosting extension's job list.
- Apps: lagrange_hosting.
- A product that sets no config gets the defaults; a user whose idle workspace lost its `_build` sees one slower first start.

## Consumers

- Every product hosting tenants through `lagrange_hosting` (Axonn, Reelsberry): idle workspaces shrink to sources plus `deps`.
  Cost: the first start of a swept workspace compiles it cold (minutes, once).
  Escape hatch: `config :lagrange_hosting, WorkspaceSweepWorker, enabled?: false`.
- A gateway that runs tenant sandboxes for a product: its workspace disk stops growing without bound.
  Cost: one cold compile for a swept idle workspace.
  Escape hatch: raise `idle_build_days`.

## Evidence

- Measured on production host 130, 2026-12-06, read only: disk 119G with 1.7G free; workspace about 950M (`.slots/a` 348M, `.slots/b` 413M, root `_build` 140M, `deps` 40M); one tenant 126 workspaces, 11G, 48 untouched for 7 or more days; nothing sweeps them.
