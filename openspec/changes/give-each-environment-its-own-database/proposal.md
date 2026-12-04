## Why

Axonn's `run-simple-projects-on-the-platform` (task 3.3,
`axonn@cab56c288:openspec/changes/run-simple-projects-on-the-platform/tasks.md:308`) runs a simple
project's data on the platform with no sandbox per environment. Today a
tenant database exists only for a sandbox: `DataStore.create/2` names it
`sandbox_<uuid>` from the sandbox id, creates one role that holds every
right on it, and `ReapStorage` claims a store only through a sandbox
record, so a database with no sandbox is an orphan (`sandbox/FR-268`)
and would be reaped. Environments (development, staging, production)
have no database of their own, and the application's role can change
its own schema at run time.

## What Changes

- **An environment owns a database (`sandbox/FR-1569`).** `DataStore`
  creates a store for an environment, named from the environment's id
  (`env_<id>`), not from a sandbox. `ReapStorage` claims environment
  stores, so a live environment's database is never an orphan; deleting
  the environment releases it to the existing grace and retention.
- **A row role and a migrator (`sandbox/FR-1570`).** Each store gets two
  roles. The migrator owns the schema and every table and is the only
  role that runs DDL, through `Ecto.Migrator` in the deploy's migrate
  phase. The application's role holds DML on every table and sequence,
  present and future, and owns none. The platform's own connections to
  the store carry `statement_timeout` and a per-role connection limit.
  This applies `split-the-database-owner-from-the-app-role` to tenant
  stores.
- **Pools open on demand (`sandbox/FR-1571`).** The platform opens a
  connection pool to an environment's store on its first request and
  closes it after an idle period, so a host with many quiet
  environments holds no idle connections for them.

## Non-Goals

- Moving existing sandbox stores: a sandbox keeps `sandbox_<id>` and its
  single role until it is rebuilt.
- Request handling for tenant sites: `take-tenant-site-requests-through-a-product-seam`.
- Backups: the existing per-store backup reads the new stores the same
  way.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `hosting`: `sandbox/FR-1569`, `sandbox/FR-1570`, `sandbox/FR-1571`.

## Consumers

- Axonn: task 3.3 of `openspec/changes/run-simple-projects-on-the-platform/tasks.md` provisions each simple project's environments with these
  stores and runs its migrations through the migrator.
- Reelsberry: none today.

Cost: one identifier form, one claim source in `ReapStorage`, one more
role per store, one pool registry.
Escape hatch: sandbox stores are unchanged; an environment without a
store behaves as today.

## Impact

- `lagrange_hosting`: `DataStore` (identifier, roles, grants),
  `ReapStorage` (claims), `Provision` (environment path), the deploy's
  migrate phase, a pool registry under the hosting supervisor.

## Evidence

Read on Lagrange 46282fbd4c and Axonn `axonn-specs-1203`, 2026-12-03.

| What | Where |
|---|---|
| Task 3.3, reading 2.6, design D3 | Axonn `openspec/changes/run-simple-projects-on-the-platform/tasks.md`, `design.md` |
| The store is named from the sandbox id | `packages/lagrange_hosting/lib/lagrange/hosting/data_store.ex:37`, `packages/lagrange_hosting/lib/lagrange/hosting/data_store.ex:65` |
| One role gets every right | `packages/lagrange_hosting/lib/lagrange/hosting/data_store.ex:10` to `:15` |
| Created only on the sandbox path | `packages/lagrange_hosting/lib/lagrange/hosting/provision.ex:328`, `packages/lagrange_hosting/lib/lagrange/hosting/provision.ex:463` |
| Stores claimed through sandboxes only | `packages/lagrange_hosting/lib/lagrange/hosting/reap_storage.ex:3` |
| Owner and application roles for a product repo | `openspec/changes/split-the-database-owner-from-the-app-role/proposal.md` |
