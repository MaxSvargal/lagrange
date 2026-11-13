## Context

Read on `fe6b72b18`, ash 3.37.2. `SetTenantSetting`, added by
`Lagrange.Resource.Transformers.RowLevelSecurity` to every resource carrying
the derived policy, takes the query's tenant and calls
`Lagrange.Resource.RowLevelSecurity.put/2` inside a transaction, or
`outside_transaction/1` (a warning) outside one. The platform repo's
`on_transaction_begin/1` sets the tenant a transaction's reason carries.

Ash's own paths do not cover a read outside a transaction:

- A read action with `transaction? true` runs in `Ash.DataLayer.transaction/4`
  with `tenant:` in the reason, which `begin/2` would set. But
  `Ash.Actions.Aggregate` (`Ash.count`, `Ash.aggregate`, `Ash.exists?`) opens
  no transaction whatever the action says, and the option is compile-time,
  so it costs a transaction with the switch off too.
- `Ash.Query.around_transaction/2` from a preparation is skipped for a query
  that is not yet built: `Ash.Actions.Read.run/3` runs the around hooks
  before `do_run/3` calls `for_read`, which runs the preparations.

AshSql's `dynamic_repo/3` returns `data_layer.repo` from the query's context
when it is set, and AshPostgres runs reads, aggregates and existence checks
through that repo's `all/2` and `one/2`. RESHER uses exactly this:
`QueryInTenant` sets `data_layer.repo` to `Resher.Repo.InTenant`, whose
`all`, `one` and `exists?` run the query in a transaction after setting the
tenant, and which delegates every other function to `Resher.Repo`.

## Goals / Non-Goals

**Goals:** every Ash read path of a tenant table outside a transaction sees
its tenant's rows with the switch on, and costs nothing with it off.

**Non-Goals:** one transaction for a whole screen interval; settings other
than the tenant.

## Decisions

### D1. A read facade per platform repo, chosen through the query's context

`use Lagrange.Platform.Repo` defines `<Repo>.TenantReads` once the repo has
compiled (an `@after_compile` callback, so the repo's function list is
known). The facade's `all/1,2`, `one/1,2` and `exists?/1,2` read the tenant
from the query's `data_layer` context and run the call in
`transaction/2`, setting the tenant first with `RowLevelSecurity.set/2`.
Every other function delegates to the repo, so AshPostgres sees the repo's
config, extensions and dynamic repo unchanged.

`SetTenantSetting` sets `data_layer: %{repo: facade, tenant: id}` when the
switch is on, the read has a tenant, it runs outside a transaction and the
resource's read repo is a platform repo. Inside a transaction it calls
`put/2` as today. A read repo that is not a platform repo keeps the warning,
and a `data_layer.repo` the read already carries is left as it is.

- Alternative: `transaction? true` on every read action of a tenant table.
  Rejected: aggregates and existence checks ignore it, and it costs with the
  switch off.
- Alternative: an `around_transaction` hook from the preparation. Rejected:
  Ash skips it for a query built inside `Ash.read/2`.
- Alternative: products wrap reads in `with_tenant/2`. Rejected: hundreds of
  sites in RESHER, and a forgotten one is an empty screen, not a failing
  test.
- Alternative: `SET` the tenant for the session. Rejected:
  `platform/FR-078/S4` forbids a setting that outlives the transaction.

### D2. The facade sets the tenant on every call

Each facade call sets the tenant inside its own transaction. It never relies
on the connection's state, so a test sandbox, where the facade's transaction
is a savepoint and a local setting survives it until the test's own
transaction ends, cannot carry one tenant's setting into another tenant's
read.

### D3. Decided at run time, by the switch

The preparation reads `RowLevelSecurity.enabled?/0` per read, so a product
with the switch off issues exactly the queries it issues today
(`platform/FR-249/S5`).

### D4. A related read is routed by its own preparation

A load runs the related resource's read action, whose own preparation
routes it. An aggregate or `exists` expression inside the parent's query
runs in the parent's facade transaction and so under its tenant. A parent
without the policy (no tenant table) that loads an aggregate over a tenant
child runs its query outside a transaction, and the child's rows are not
seen: Risks.

## Enforcement

`platform/FR-249/S1` to `S6` in `packages/lagrange_kernel/test/lagrange/tenant_read_transaction_test.exs`
under `LagrangeTestKit.RowLevelSecurity.enforced/3`; S6 on a separate
one-connection pool, as `platform/FR-078/S4` is tested.

## Risks / Trade-offs

- [Three statements more per read with the switch on] -> task 3.1 measures
  a list read and a count on the fixture with the switch off and on, and
  records the numbers in the change's design before RESHER drops its
  wrapper. A per-screen transaction is the follow-up if they matter.

  MEASURED 2026-11-13, local Postgres server 18.6 (the repo's minimum is
  17; the local container runs 18.6), host load average 17 to 25 from other
  lanes. 50 rows of one tenant in `TenantNote`; `Notes.list_notes!/1` and
  `Ash.count!/2` with the tenant's scope, 20 warm-up runs then the median
  of 200 timed with `:timer.tc/1`, in the order off, on, off, on, twice:

  | Read | Switch off (us) | Switch on (us) |
  |---|---|---|
  | list of 50, round 1 | 958, 1012 | 2008, 2675 |
  | list of 50, round 2 | 546, 883 | 2175, 3602 |
  | count, round 1 | 636, 623 | 2014, 2724 |
  | count, round 2 | 431, 834 | 2618, 1883 |

  The switch adds about 1 to 2.7 ms per read here. The test sandbox turns
  the read's transaction into a savepoint, so the three extra statements are
  `SAVEPOINT`, `set_config` and `RELEASE`; outside the sandbox they are
  `BEGIN`, `set_config` and `COMMIT`. Command: a temporary, uncommitted
  ExUnit file in `packages/lagrange_kernel/test/lagrange/` holding the loop
  above, run with `cd packages/lagrange_kernel && MIX_DEPS_PATH="$PWD/../../deps"
  mix test <that file>`. The load makes the spread wide; a quiet host and a
  pool outside the sandbox give the figure RESHER should weigh before it
  drops `InTenant`.
- [A parent without the policy aggregates over a tenant child] -> its
  answer counts no child row with the switch on. The task's test proves the
  case it supports (a tenant parent); the usage rules tell a product to give
  such a parent the tenant's transaction with `with_tenant/2`.
- [A product's own `data_layer.repo` in a read's context] -> the preparation
  leaves a `data_layer.repo` it did not set, so RESHER's `InTenant` keeps
  working until RESHER removes it.

## Migration Plan

No product change. RESHER removes `Resher.Repo.InTenant` and `QueryInTenant`
in its change 151 once this lands and its `app.identity_id` setting is gone.
Rollback: revert; reads outside a transaction return to the warning.

## Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `Resher.Repo.InTenant` and `Resher.Tenancy.Preparations.QueryInTenant` (RESHER) | Extracted: the facade and the context routing. Its second setting and its screen-interval transaction stay in RESHER. |
| `Lagrange.Resource.Preparations.SetTenantSetting` | Extended: it routes the read instead of warning. |
| `Lagrange.Resource.RowLevelSecurity.set/2`, `enabled?/0` | Reused as is. |
| `Lagrange.Platform.Repo.with_tenant/2` | Kept for raw queries; the facade calls the same `set/2`. |
| Ash read action `transaction?` | Rejected (D1): aggregates ignore it. |
| `Ash.Query.around_transaction/2` | Rejected (D1): skipped for a query built inside `Ash.read/2`. |
| `AshSql.dynamic_repo/3` | The hook the facade is chosen through. |
