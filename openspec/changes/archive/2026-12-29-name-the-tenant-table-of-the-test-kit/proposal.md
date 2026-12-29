## Why

`LagrangeTestKit.Database.delete_tenant!/2` (`packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex:487`) deletes a tenant's own row from the fixed table `tenants`. A product whose tenant resource lives in another table (`companies`) is never cleaned, so its committing tests leak rows.

## What Changes

- `tenant_table:` of `config :lagrange_test_kit, LagrangeTestKit.Database` names the table of the tenant rows; the default stays `"tenants"`. `Database.tenant_table/0` reads it, and `delete_tenant!/2` and the world sweep use it (`testing/FR-2190`).

## Impact

Skipped: deriving the table from a tenant resource module, since the kit names no product resource and a table name is all the delete needs.
