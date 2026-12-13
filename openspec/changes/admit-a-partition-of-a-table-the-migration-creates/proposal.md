## Why

`mix lagrange.migrations.check` refuses a migration a product's ledger generator writes. The generator creates a journal table with `PARTITION BY RANGE (period)`, then one `execute` holding a `DO $$ BEGIN ... END $$` block that creates the default and yearly partitions of that table, each with its row policy. Every table in it is created by that one migration, so no serving release reads any of them, yet the classifier of `deployment/FR-072` reads the block as unclassifiable and withholds the migration (see `## Evidence`). `deployment/FR-383` admits row level security on a table the migration creates, one statement per string; nothing admits a partition (`packages/lagrange_kernel/lib/lagrange/platform_migration_classifier.ex`).

Marking the migration `@contraction true` would be a false claim: it drops and narrows nothing.

## Evidence

- RESHER main `0c7c574ab`, change 60, 2026-12-13: `resher@0c7c574ab:priv/repo/migrations/20261213124457_add_stock_demand_ledger.exs:73` opens the block `execute("""\nDO $$\nBEGIN\nCREATE TABLE IF NOT EXISTS inventory_stock_demand_movements_default PARTITION OF inventory_stock_demand_movements DEFAULT; DROP POLICY IF EXISTS tenant_isolation ON ...; ALTER TABLE ... ENABLE ROW LEVEL SECURITY; ALTER TABLE ... FORCE ROW LEVEL SECURITY; CREATE POLICY tenant_isolation ON ...` and the same for `_y2020` to `_y2030`; `inventory_stock_demand_movements` is created by a plain `create table` at line 11 of the same `up/0`. `mix lagrange.migrations.check` in RESHER is red on this file and on nothing else.
- The block is written by `resher@0c7c574ab:lib/resher/ledgers/partitions.ex:65` (`statements/3`): `CREATE TABLE IF NOT EXISTS <table>_<suffix> PARTITION OF <table> <DEFAULT | FOR VALUES FROM (...) TO (...)>`, then `DROP POLICY IF EXISTS tenant_isolation ON` the partition and its row level security. Eight earlier ledger migrations on RESHER main (`20261211061555_add_stock_ledgers.exs` to `20261212105321_add_tax_settlements.exs`) hold the same shape: 192 partition creates, 212 `DROP POLICY IF EXISTS`, no `ATTACH`.

## What Changes

- **A partition of a table the migration creates is additive (`deployment/FR-9339`).** One literal `execute` string, bare or in one `DO $$ BEGIN ... END $$`, is additive when it holds a partition statement and every statement is a `CREATE TABLE [IF NOT EXISTS] p PARTITION OF t` or `ALTER TABLE t ATTACH PARTITION p` on created tables, row level security of `deployment/FR-383` on a created table, or `DROP POLICY IF EXISTS` on a partition the same string made. A partition so made counts as created for the rest of the body.
- Anything else in the string, a partition of a table that exists before, and a string without a partition stay unclassifiable; the one-statement rule of `deployment/FR-383` holds for every other string.

## Non-Goals

- Reading any other `DO` block or PL/pgSQL.
- Admitting a partition of an existing table: it takes the parent under an exclusive lock a serving release waits on.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-9339` (added), extending the rule of `deployment/FR-383`.

## Metric

- Generated migrations refused by `mix lagrange.migrations.check` for a partition block: 1 in RESHER on 2026-12-13 (`resher@0c7c574ab`, change 60). Target: 0.

## Impact

- `packages/lagrange_kernel/lib/lagrange/platform_migration_classifier.ex` (the created-tables pass),
  `packages/lagrange_kernel/test/lagrange/platform/migration_classifier_partition_test.exs` (new),
  `packages/lagrange_kernel/test/fixtures/migrations/partitioned_ledger.exs` (new, the generated migration with its module renamed).

## Consumers

- RESHER: `packages/lagrange_kernel/lib/mix/tasks/lagrange.migrations.check.ex` classifies every migration of a product against the serving release (`deployment/FR-235`), and a publish reads the same classifier through `packages/lagrange_hosting/lib/lagrange/hosting/publish/migrate.ex`.
- Generic: any product that partitions a table it creates, in raw SQL, gets the same verdict, with no product name in the classifier.
- Cost: a partition block is no longer recorded as withheld, so a deploy ledger lists fewer rows.
- Escape hatch: revert `partitions_on/2` in `packages/lagrange_kernel/lib/lagrange/platform_migration_classifier.ex`; the block then reads as before.
