## Why

`Lagrange.Tenancy.Purge` removes an organization's rows from tables no
resource owns, and the list is fixed in the kernel:
`@unowned [{"sandbox_availability_backfill", "owner_ref"}]`
(`packages/lagrange_kernel/lib/lagrange/tenancy/purge.ex:23`). That table is
Axonn's: its migration `20260903175000_backfill_derived_availability.exs`
creates it, and no Lagrange migration does. So `Purge.run/1` raises
`undefined_table` in every other product's database, Reelsberry included, and
in every package test database. Four tests work around it by creating the
table first (`packages/lagrange_engine/test/lagrange/engine/tenants/run_content_test.exs:60`,
`packages/lagrange_kernel/test/lagrange/tenancy/content_offboarding_test.exs:48`,
`packages/lagrange_kernel/test/lagrange/platform_row_level_security_test.exs:206`,
`packages/lagrange_web_kit/test/lagrange/tenancy/export_test.exs:391`).

MEASURED 2026-12-04 on `orch/int-fix-1204`: `tenancy/FR-016/S4` failed inside
`Purge.run/1` with the table missing until the test created it.

## What Changes

- **`tenancy/FR-042`: a product names its unowned tables.** `Purge.run/1`
  takes the unowned tables from `config :lagrange, Lagrange.Tenancy,
  unowned_tables: [{table, tenant_column}]`, default `[]`. The kernel names no
  product table. Axonn sets its `sandbox_availability_backfill` row in its own
  config, so its offboarding removes the same rows as today.

## Out of scope

- Moving the backfill table under an Ash resource: Axonn decides that.

## Consumers

- Axonn: `apps/axonn/priv/repo/migrations/20260903175000_backfill_derived_availability.exs` creates `sandbox_availability_backfill`; its config names the table so its offboarding keeps removing those rows.
- Reelsberry: has no such table; its offboarding stops raising `undefined_table`.

Cost: one config read in `Purge.unowned/0`, one Axonn config row.
Escape hatch: a product that names no table purges exactly its declared resources, as every package test database does today after its workaround.

## Impact

- `packages/lagrange_kernel/lib/lagrange/tenancy/purge.ex` and its tests; the
  four test workarounds above are dropped.
- Axonn: one config row (`config/config.exs`) in the same release as the
  Lagrange pin that carries this change.
