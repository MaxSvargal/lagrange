## 1. The classifier

- [x] 1.1 Write `deployment/FR-072/S4` to `S6` first: S4 and S5 in `packages/lagrange_kernel/test/lagrange/migrations_check_test.exs`, S6 in `packages/lagrange_kernel/test/lagrange/platform/migration_classifier_test.exs`; S4 and S6 are red while `sql_category/1` knows only index creation. Then add the guarded extension form of design D1 to `Lagrange.Platform.MigrationClassifier`. Verify S4 to S6 and the other tests of both files. Oracle: S5 passes before and after the change, so a form that ignored `IF NOT EXISTS` fails it. Fault-injection plan: make the extension clause answer `:unclassifiable`; S4 and S6 fail. {tokens: 40000}
  Fault-injection: packages/lagrange_kernel/lib/lagrange/platform_migration_classifier.ex -- made the extension clause answer :unclassifiable
  Caught-by: packages/lagrange_kernel/test/lagrange/migrations_check_test.exs -- "an execute creating an extension if it is absent is additive and passes"

## 2. Gates

- [x] 2.1 Run `GATEHOUSE_LOCAL_ONLY=1 mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate read-create-extension-as-additive --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 20000}
