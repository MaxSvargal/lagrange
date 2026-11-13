## Why

With the row-level security switch on (`platform/FR-078`), a tenant table
admits a row only in a transaction whose `lagrange.tenant` is set. The
platform sets it in the repo's `on_transaction_begin` and in
`Lagrange.Resource.Preparations.SetTenantSetting`, but the preparation sets
it only when the read already runs in a transaction. Outside one it logs a
warning and the read returns nothing (`Lagrange.Resource.RowLevelSecurity.outside_transaction/1`).
Ash reads run outside a transaction by default: a screen's list, a count, a
search, a job's read. A product that turns the switch on shows its owner an
empty order list unless it wraps every read in `with_tenant/2` or writes its
own repo wrapper.

RESHER change `151-move-onto-lagrange-platform` (SCR-007, variant A,
accepted 2026-11-13) keeps its own wrapper, `Resher.Repo.InTenant` with the
preparation `QueryInTenant`, only until the platform gives an Ash read of a
tenant table a transaction carrying its tenant.

## What Changes

- With the switch on, an Ash read, aggregate or existence check of a
  resource carrying the derived policy, run for a tenant outside a
  transaction, runs each query in a transaction that sets the tenant first.
- `use Lagrange.Platform.Repo` gives each platform repo a read facade, and
  `SetTenantSetting` routes such a read through it. Inside an open
  transaction the read sets its tenant as today.
- With the switch off, reads open no transaction: no cost until a product
  turns it on.
- The warning of `outside_transaction/1` remains only for a read whose repo
  is not a platform repo, which has no facade.
- New requirement `platform/FR-249`; `platform/FR-078` is unchanged.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: `platform/FR-249` (an Ash read of a tenant table runs in its
  tenant's transaction).

## Impact

- `lagrange_kernel`: `Lagrange.Platform.Repo` defines the read facade; tests
  over the existing `TenantNote` fixture.
- `lagrange_resource`: `SetTenantSetting` and `Lagrange.Resource.RowLevelSecurity`.
- Products: none must change. With the switch on, each read of a tenant
  table outside a transaction issues three statements more (`BEGIN`, the
  setting, `COMMIT`); task 3.1 measures the cost.

## Consumers

- RESHER: `lib/resher/repo/in_tenant.ex` with
  `lib/resher/tenancy/preparations/query_in_tenant.ex` runs this today for
  every read of a company table (its `tenancy/FR-003`); change 151 removes
  both once this lands and its `app.identity_id` setting is gone.
- Axonn and Reelsberry: any screen, count or job read of a tenant table once
  they turn the switch on.

Cost: one facade module per platform repo and one branch in an existing
preparation.
Escape hatch: the switch left off, or a read run inside the product's own
`with_tenant/2`, which the preparation leaves as it is.

## Non-Goals

- One transaction per screen interval (RESHER's `callback_transaction/3`,
  its change 163): a separate change, after the per-read cost is measured.
- A second setting beside the tenant (RESHER's `app.identity_id`): RESHER
  drops it with its own membership pointer.
- Reads through the system repo: they bypass row-level security and keep
  doing so (`platform/FR-078/S5`).
- Writes: `SetTenantSetting`'s change already opens a transaction for them.

## Assumptions

- AshPostgres runs every read, aggregate and existence query through
  `repo.all/2` or `repo.one/2` of the repo `AshSql.dynamic_repo/3` returns,
  which honours `data_layer.repo` in the query's context (ash_postgres 2.x,
  ash_sql as locked on `fe6b72b18`).
- A related read Ash runs for a load is its own read action, so its own
  preparation routes it.
