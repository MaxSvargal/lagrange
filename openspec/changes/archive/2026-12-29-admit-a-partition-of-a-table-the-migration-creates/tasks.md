## 1. The classifier (`deployment/FR-9341`)

- [x] 1.1 Write `deployment/FR-9341/S1` to `S5` in `packages/lagrange_kernel/test/lagrange/platform/migration_classifier_partition_test.exs`, with the generated ledger migration as the fixture `packages/lagrange_kernel/test/fixtures/migrations/partitioned_ledger.exs`; then add `partitions_on/2` to the created-tables pass of `packages/lagrange_kernel/lib/lagrange/platform_migration_classifier.ex`. {tokens: 40000} {tier: standard}
  Verify: `lagrange-lane-run lagrange files:packages/lagrange_kernel/test/lagrange/platform/migration_classifier_partition_test.exs,packages/lagrange_kernel/test/lagrange/platform/migration_classifier_row_level_security_test.exs,packages/lagrange_kernel/test/lagrange/platform/migration_classifier_created_table_test.exs --wait 600` prints `Result: 18 passed`.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/platform_migration_classifier.ex -- `partition_step/2` admits a `PARTITION OF` whatever its parent.
  Caught-by: packages/lagrange_kernel/test/lagrange/platform/migration_classifier_partition_test.exs -- `deployment/FR-9341/S4`.

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.approve --check`, `mix openspec.check` and `openspec validate admit-a-partition-of-a-table-the-migration-creates --strict`. Verify each exits 0. {tokens: 10000} {tier: gate}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
