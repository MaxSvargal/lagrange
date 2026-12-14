## Context

The owner's decision is quoted in proposal.md. Every kind already has a
destroy path; this change sequences them per host behind a dry run.

## Evidence

- `packages/lagrange_hosting/lib/lagrange/hosting/destroy.ex:28`:
  `destroy_sandbox/2` is retry-safe and keeps the registry row on a partial
  destroy, so a rerun finds what is left.
- `packages/lagrange_hosting/lib/lagrange/hosting/store_snapshots.ex:284`:
  retention deletes the file, then marks the row `:reaped`.
- `packages/lagrange_storage/lib/lagrange/storage/backend.ex:163`:
  `rm_rf/1` dispatches by the workspace's home, local or a remote gateway.
- `packages/lagrange_hosting/lib/lagrange/hosting/beam/workspace_home.ex`:
  a workspace homed on a gateway has a row keyed `<tenant>/workspaces/<env>`.
- `packages/lagrange_hosting/lib/mix/tasks/lagrange.hosting.workspace.prune.ex`:
  the list-then-`--yes` shape and the `mix host.eval` route this task copies.

## Goals / Non-Goals

**Goals:** one dry-run-by-default command per host; idempotent reruns; a
failed item never stops the others.

**Non-Goals:** see proposal.md.

## Decisions

- **D1. One sweep for every kind.** `Lagrange.Hosting.Wipe.sweep/5` counts
  items, removes each with `yes`, and logs a failure with the item's id and
  reason. The product port builds its reports with the same function, so
  counting and failure handling have one source.
- **D2. Order.** The product first (its delete paths may release sandboxes
  themselves), then sandboxes, then workspaces (a running sandbox holds its
  workspace), then store snapshots.
- **D3. Workspaces.** The keys are the union of the directories under
  `<storage root>/<tenant>/workspaces/` and the `WorkspaceHome` rows. Each is
  removed with `Lagrange.Storage.Backend.rm_rf/1`, then its home row is
  destroyed. A key not shaped `<tenant>/workspaces/<env>` is refused as a
  failure, never joined to the root.
- **D4. Snapshots** go through the retention step, now public as
  `StoreSnapshots.reap_snapshot/1`: file first, then the row `:reaped`.
- **D5. Product port.** `wipe_tenant_work/1` is an optional callback of
  `Lagrange.Hosting.Product`, called with `yes:`. A product without it adds
  no report.
- **D6. Where it runs.** `mix lagrange.hosting.wipe` evaluates
  `Lagrange.Hosting.Wipe.main/1` on the serving node through `mix host.eval`,
  as `lagrange.hosting.workspace.prune --gateways` does. On the host itself:
  `bin/<product> rpc 'Lagrange.Hosting.Wipe.main(yes: false)'`.

## Risks / Trade-offs

- [A wipe removes paying tenants' work] -> dry run by default; `--yes` is
  explicit; accounts and billing are out of scope by construction.
- [A gateway is unreachable] -> its workspaces fail with the reason and stay
  listed; the rerun retries them.

## Forward review

### Related changes

- None required. The prod-sandbox fallback to gw2 is the owner's standing rule, not a change here.

### Options

Two-way door: an optional callback, a new module and a mix task; nothing existing changes shape.

### Load and time budget

One read per kind, then one destroy call per item, sequential; a host of a few hundred sandboxes takes minutes.

### Complexity

O(items) per kind.

### Resource bounds

The listings are held in memory, bounded by the host's rows and workspace directories.

### Recursion and re-entry

A rerun is the retry: each destroy path treats an absent resource as done.

### Failure and degraded mode

A failed item or listing is logged and reported; the run goes on. An unreachable gateway leaves its workspaces for the rerun.

### Security and tenancy

Operator-only: run through `mix host.eval` or `bin/<product> rpc`. A workspace key is checked for shape before it reaches the backend. Accounts and billing are not read.

### Public interface

`Lagrange.Hosting.Wipe.run/1`, `sweep/5`, `main/1`, `mix lagrange.hosting.wipe`, the optional callback `wipe_tenant_work/1`, `StoreSnapshots.reap_snapshot/1`. Compatible.

### Observability

One line per kind with found, removed and failed, one line per failure with id and reason, and a warning log per failure.

### Second and third step

Each product implements the callback when it needs a host wipe; a per-tenant wipe would reuse `sweep/5` with a filtered listing.

### Grounding

`packages/lagrange_hosting/lib/lagrange/hosting/destroy.ex:28-75`,
`packages/lagrange_hosting/lib/lagrange/hosting/store_snapshots.ex:284-325`,
`packages/lagrange_storage/lib/lagrange/storage/backend.ex:160-165`.
