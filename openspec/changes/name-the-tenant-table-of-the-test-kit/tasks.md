## 1. The configurable tenant table

- [x] 1.1 Add `Database.tenant_table/0`, use it in `delete_tenant!/2` and the world sweep, and write `testing/FR-2190/S1` and `S2` in `packages/lagrange_test_kit/test/examples/tenant_table_test.exs`. Verify the test file. {tier: mechanical}
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex:502 -- `delete_tenant!/2` deletes from `"tenants"` instead of `tenant_table()`
  Caught-by: packages/lagrange_test_kit/test/examples/tenant_table_test.exs:23 -- a declared tenant table is deleted with its tenant
