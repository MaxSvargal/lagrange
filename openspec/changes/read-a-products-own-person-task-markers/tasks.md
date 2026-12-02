## 1. Product markers

- [x] 1.1 Write `coding-loop/FR-891/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/product_person_marker_test.exs`; S1 is red on the base, which reads only `{person:` and `(attended`. Then read the setting in `attended/1` of `packages/lagrange_loop/lib/lagrange/loop/tasks.ex` (design D1). Verify the new file and the existing tasks tests pass. Oracle: a reader of the built-in markers only leaves 2.4 unattended and fails S1. {tokens: 15000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/tasks.ex -- the setting read but not applied
  Caught-by: packages/lagrange_loop/test/lagrange/loop/product_person_marker_test.exs -- "coding-loop/FR-891/S1 a product marker makes a task attended"
- [x] 1.2 Write `coding-loop/FR-891/S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/person_migration_product_marker_test.exs`; red on the base. Then add the markers as legacy forms in `packages/gatehouse_openspec/lib/gatehouse/open_spec/person_migration/tasks.ex` (design D2). Verify the new file passes. Oracle: a rewrite that keeps the marker text fails S3. {after: 1.1} {tokens: 15000}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/person_migration/tasks.ex -- the marker left on the line after the rewrite
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/person_migration_product_marker_test.exs -- "coding-loop/FR-891/S3 the migration rewrites the product marker"

## 2. Gates

- [ ] 2.1 Run the lane gate on the check host, `mix gatehouse.openspec.check` and `openspec validate read-a-products-own-person-task-markers --strict`. Verify each exits 0. {after: 1.2} {no-behavior: gate runs; no logic} {tokens: 8000}
