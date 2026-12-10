## Why

The owner decided on 2026-12-08 (translated): "One command deletes every
project, site, sandbox, workspace directory and store snapshot on a host
through the platform's own destroy paths. Accounts, organizations,
subscriptions, payments and invoices are untouched. Default is a dry run
that prints counts per kind; it deletes only with an explicit `--yes` flag.
Prod sandboxes come back only as an emergency fallback when the sandbox
gateway (gw2) is full."

Today each kind has its own destroy path and none of them sweeps a host:
`Lagrange.Hosting.Destroy.destroy_sandbox/2`
(`packages/lagrange_hosting/lib/lagrange/hosting/destroy.ex:28`) reclaims
one sandbox, `Lagrange.Hosting.StoreSnapshots.reap/0`
(`packages/lagrange_hosting/lib/lagrange/hosting/store_snapshots.ex:284`)
reaps only snapshots beyond retention, the workspace directories are
reached only through `Lagrange.Storage.Backend`
(`packages/lagrange_storage/lib/lagrange/storage/backend.ex:163`), and a
project's deletion belongs to the product (`delete_project/2` of
`Lagrange.Hosting.Product`,
`packages/lagrange_hosting/lib/lagrange/hosting/product.ex:15`). Clearing a
host means hand-written evals per kind.

## What Changes

- **`hosting/FR-1960`: `mix lagrange.hosting.wipe [--host NAME] [--yes]`
  counts, and with `--yes` removes, every sandbox, workspace and store
  snapshot of a host through their existing destroy paths, logging each
  failure with its id and going on.**
- **`hosting/FR-1961`: the product port gains the optional callback
  `wipe_tenant_work/1`, through which the product removes its projects and
  sites by its own delete paths; Lagrange names no product.**

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `hosting`: hosting/FR-1960, hosting/FR-1961 (added).

## Non-Goals

- Accounts, organizations, subscriptions, payments and invoices: never read
  or changed by the wipe.
- Running the wipe on any host. The operator runs it.
- The product's implementation of `wipe_tenant_work/1`: Axonn implements it
  in its own repository against this callback.
- Bringing prod sandboxes back as the default placement: they stay an
  emergency fallback for when gw2 is full.

## Metric

- Kinds a host wipe needs by hand now: 5 (projects, sites, sandboxes,
  workspaces, store snapshots). Target: 0, one command.

## Consumers

- Every host's operator, through `packages/lagrange_hosting/lib/mix/tasks/lagrange.hosting.wipe.ex`, which sweeps the sandboxes, workspaces and snapshots of any product.
- Axonn: implements `wipe_tenant_work/1` for its projects and sites; Reelsberry and RESHER: none until they need a host wipe.

Generic: the platform kinds (sandboxes, workspaces, store snapshots) serve every product with no callback; the callback only adds a product's own records.

Cost: one optional callback, one sweep function, one mix task.
Escape hatch: a product without the callback keeps its projects and sites; the platform kinds are still wiped.

## Impact

- `lagrange_hosting`: `Lagrange.Hosting.Wipe`, `mix lagrange.hosting.wipe`,
  `Lagrange.Hosting.StoreSnapshots.reap_snapshot/1` (the retention step,
  made public), the optional callback on `Lagrange.Hosting.Product`.
- `test/lagrange/hosting/wipe_test.exs`: the tests of this change.
