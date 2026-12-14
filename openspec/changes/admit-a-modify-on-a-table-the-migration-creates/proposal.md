## Why

`mix lagrange.migrations.check` refuses a migration that Ash's own generator writes. For a resource with a versions
table (AshPaperTrail), or a `belongs_to` whose target table is created later in the same migration, `mix ash.codegen`
emits `create table(:x_versions)` with a plain column, then `create table(:x)`, then
`alter table(:x_versions) do modify :version_source_id, references(:x, ...) end`. Every table is created in that one
migration, so no serving release reads any of them, yet the classifier of `deployment/FR-072` reads each `modify` as
`:narrow_type` and withholds the migration.

- RESHER, 2026-12-10 (`resher@213136ab4:priv/repo/migrations/20261210120941_add_service_tariffs.exs:1`, see `## Evidence` of the design): the migration was refused
  this way, and lane p13 reordered a generated migration by hand to pass.
- `deployment/FR-383` already admits row level security on a table the migration created earlier, "part of creating
  it: no serving release reads the table yet". The same reasoning holds for `modify` and for a constraint.

## What Changes

- **A `modify` inside `alter table(T)` is additive when `T` was created earlier in the same forward body by a plain
  `create table` (`deployment/FR-2310`).** A `create constraint` on such a table is additive too. The same operations
  on any other table, a table made by `create_if_not_exists`, one made after the alter, or one in another `prefix`,
  keep their category. `remove` keeps its category.
- A non-concurrent `create index` or `create unique_index` is already additive on any table (`@additive_creates`),
  so the rule needs no change for it; `deployment/FR-2310/S1` states it so it cannot regress.

## Non-Goals

- Reading a `modify` on an existing table for its real old type (`deployment/FR-072`, the `alter` block does not carry it).
- Reordering a generated migration: the classifier reads it as written.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-2310` (added), extending the rule of `deployment/FR-383`.

## Metric

- Generated Ash migrations that create a versions table or a forward reference and are refused by
  `mix lagrange.migrations.check`: 2 in RESHER on 2026-12-10 (`resher@213136ab4`, lane p13). Target: 0.

## Impact

- `packages/lagrange_kernel/lib/lagrange/platform_migration_classifier.ex` (the created-tables pass),
  `packages/lagrange_kernel/test/lagrange/platform/migration_classifier_created_table_test.exs` (new).

## Consumers

- RESHER: `packages/lagrange_kernel/lib/mix/tasks/lagrange.migrations.check.ex` classifies every generated migration of a product, and a product's first publish reads it through `packages/lagrange_hosting/lib/lagrange/hosting/publish/migrate.ex`.
- Generic: any product on Ash with AshPaperTrail or a forward `belongs_to` gets the same verdict, with no product name in the classifier.
- Cost: a `modify` or constraint on a created table is no longer recorded as withheld, so a deploy ledger lists fewer rows.
- Escape hatch: revert the pass in `packages/lagrange_kernel/lib/lagrange/platform_migration_classifier.ex`; an operation then reads as before.
