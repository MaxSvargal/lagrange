## Why

Tenant isolation is enforced in the application only (Ash attribute
multitenancy, `Verifiers.TenantIsolation`, the `ash_way` source rule). A
raw query, a fragment that drops the tenant, or a bug in a preparation
reads another organization's rows, and Postgres does not stop it. Row-level
security is deferred (user, 2026-10-29: "ok to defer, but prepare for it,
automate and sync with Ash, reuse existing solutions"); this change makes
turning it on a config switch, not a project.

Depends on: `prove-tenant-isolation-in-the-test-kit` (its helper runs with
RLS on), `split-the-platform-package` (the repo and the tenancy kernel
settle first).

## What Changes

- **Policies derived, not hand-written.** A Spark transformer on
  `Lagrange.Resource` reads each resource's tenant declaration (the
  `tenant_content` `key`, or the attribute multitenancy attribute) and adds
  an ash_postgres `custom_statements` entry per table: `ENABLE` and
  `FORCE ROW LEVEL SECURITY` plus one policy
  `USING (<key> = current_setting('lagrange.tenant', true)::uuid)` with the
  same `WITH CHECK`. `mix ash.codegen` writes them into migrations, as
  `Lagrange.Engine.Artifact` already does (`engine/artifact.ex:32`).
- **The same source as the purge.** The transformer covers exactly the
  resources `Lagrange.Tenancy.Content.resources/0` returns plus every
  `isolated?(true)` resource; a resource with `removed_with` and no tenant
  column gets a policy through its parent key (`EXISTS` on the parent).
- **Shipped off.** The generated statements create the policies with
  `ENABLE`/`FORCE` behind one switch:
  `config :lagrange_platform, :row_level_security, true`. Off, the
  migration creates the policy and a `lagrange.rls_enabled` row reads
  false; a mix task `mix lagrange.rls --enable|--disable` runs the
  `ALTER TABLE` statements, so turning it on needs no codegen.
- **Setting the tenant.** `SELECT set_config('lagrange.tenant', $1, true)`
  runs at the start of every tenant action's transaction, from the action's
  own tenant (`changeset.tenant`, `query.tenant`). The hook is
  `Lagrange.PlatformRepo.on_transaction_begin/1` when its reason carries
  the tenant; it does not today (Lagrange has no process tenant), so the
  same transformer adds a `before_action` change and preparation that set
  it. Reads outside a transaction go through
  `Lagrange.PlatformRepo.with_tenant/2`, which opens one; with RLS on, a
  tenant-table read outside both returns no rows.
- **No setting outlives its transaction.** Only `set_config(..., true)`
  (transaction-local) is used: pgbouncer runs `pool_mode = transaction`
  (`lagrange_host/.../pgbouncer.ini.j2:17`), so a session setting would leak
  to the next client.
- **Roles.** The app role owns no table; migrations run as the migrator
  role. `FORCE` is set regardless, so ownership cannot bypass a policy.
  A `lagrange_system` role with `BYPASSRLS`, used only by named system paths
  (purge, export, metering de-identification, operator console queries,
  cross-tenant sweeps), connects through a second repo config.
- **Gate.** A gatehouse check fails when a tenant table has no derived
  policy, or a derived policy has no table.

## Non-Goals

- Turning RLS on in any product. Each product flips the switch.
- Policies for non-tenant tables (plans, operators, house rows).
- Replacing Ash multitenancy; RLS is a second wall, not the first.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-078` (tenant tables carry derived
  row-level security policies behind one switch).
- `testing`: adds `testing/FR-304` (every tenant table has a policy, and
  the isolation helper runs with RLS on).

## Impact

`packages/lagrange_resource` (transformer), `lagrange_platform`
(`platform_repo.ex`, a system repo, the mix task), generated migrations in
every package and product, `lagrange_host` roles (`platform_db.yml`: the
system role), the test kit. Metric: tenant tables without a policy (target
0, gated); ratchet: the gate.

## Consumers

- axonn and Reelsberry: run `mix ash.codegen` after the pin bump and ship
  the migrations; RLS stays off until each sets the switch.

Cost: one transformer, one repo callback, one role. Escape hatch:
`mix lagrange.rls --disable`.

## Open questions

- Which role owns the tables on a host today. `platform_db.yml` creates the
  app role `NOSUPERUSER,NOCREATEDB,NOCREATEROLE`; whether migrations run as
  that role or a separate one is not verified. If the app role owns them,
  `FORCE` covers it, but a separate migrator role is the stronger setup.
- Where the tenant is set: `on_transaction_begin/1` receives only a
  reason, and Lagrange keeps no process tenant. The plan is a transformer-
  added hook; the coordinator suggested the repo callback. Both views kept
  until the implementer checks what ash_postgres passes in the reason.
- Whether operator console queries get the system role or set a house
  tenant per organization they read.
