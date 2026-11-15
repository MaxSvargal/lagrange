## 1. Classifier

- [x] 1.1 Recognise row level security on a table created earlier in the same migration as additive in `packages/lagrange_kernel/lib/lagrange/platform_migration_classifier.ex`, with the table-driven cases in `packages/lagrange_kernel/test/lagrange/platform/migration_classifier_row_level_security_test.exs` written first. Verify: the test is red on the base classifier and green after. Oracle: `deployment/FR-383/S1` to `S3`.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/platform_migration_classifier.ex -- replaced `MapSet.member?(created, table)` with `created && true` in rls_on?/2
  Caught-by: packages/lagrange_kernel/test/lagrange/platform/migration_classifier_row_level_security_test.exs -- "the same statements on a table the migration did not create stay unclassifiable"

## 2. Gates

- [x] 2.1 Run `mix precommit`, `openspec validate create-tenant-table-row-security-additively --strict` and `mix gatehouse.openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic}
