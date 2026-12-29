## 1. The classifier

- [x] 1.1 Write `deployment/FR-2310/S1` to `S4` first in `packages/lagrange_kernel/test/lagrange/platform/migration_classifier_created_table_test.exs`, red on the base. Then generalise the created-tables pass of `packages/lagrange_kernel/lib/lagrange/platform_migration_classifier.ex` to admit `modify` and `create constraint` on a created table. {tokens: 40000}
  Verify: `cd packages/lagrange_kernel && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/platform/` green (54 passed).
  Fault-injection: packages/lagrange_kernel/lib/lagrange/platform_migration_classifier.ex -- made `created_table?/3` answer true for every table name.
  Caught-by: packages/lagrange_kernel/test/lagrange/platform/migration_classifier_created_table_test.exs -- the tests on an existing table and on a table not created before (2 of 4 red).

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate admit-a-modify-on-a-table-the-migration-creates --strict`. Verify each exits 0. {tokens: 10000}
