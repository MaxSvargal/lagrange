## 1. The isolation helper runs with row-level security

- [x] 1.1 `assert_isolated/2` enables row-level security on every tenant table of its resources' repos. Verify: test keyed `testing/FR-304/S3`; oracle: a leaking fixture whose read is raw SQL still fails, named, and the policies were enabled and forced while the own-tenant reach ran.
  - Decided 2026-10-29: the own-tenant reach runs under `RowLevelSecurity.enforced/3` (policies binding the role), proving each action sets its tenant; the cross-tenant reach runs under `bypassing/3` (role exempt), so a leak in the action is named as it would leak with the switch off. Forcing both would let the database hide an application leak from a product that ships with the switch off.
  - Decided 2026-10-29: the tenant tables are those carrying the `lagrange_tenant` policy in each repo the domains' Postgres resources write through, read with `Spark.Dsl.Extension.get_opt/4`; the kit keeps no `ash_postgres` dependency outside its tests and repeats the policy name, since it cannot depend on lagrange_resource.
  - Decided 2026-10-29: the kit's test database role is a superuser, so the S3 test creates a role inside its sandbox, hands it the fixture table and runs as it; all of it rolls back.
  - Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/tenant_isolation.ex -- passed `%{}` instead of the tenant tables to the forced phase
  - Caught-by: packages/lagrange_test_kit/test/examples/tenant_isolation_row_level_security_test.exs:36 -- the helper runs with row-level security on every tenant table, and a raw-SQL leak still fails

## 2. The export with row-level security on

- [x] 2.1 `ExportRun` and `ExportDownload` read through the system repo and write through the platform repo with their own tenant. Verify: tests keyed `platform/FR-078/S5`; oracle: `AshPostgres.DataLayer.Info.repo/2` per kind, the rows written under forced policies, and the by-id, in-flight, refusal and download reads on the system role.
  - Decided 2026-10-29: reads go to `Lagrange.Resource.system_repo/0` through `repo(&Lagrange.Tenancy.Export.repo/2)`; writes stay on the platform repo, so the request stays atomic with its Oban job and with `finalize_offboarding`'s transaction, and `mix ash.codegen` keeps generating the tables' migrations into the platform repo.
  - Decided 2026-10-29: `Changes.SetRowTenant` sets each write's tenant from the row's `tenant_id`, on these two resources only; a fallback in the shared change would set a tenant for every non-multitenant tenant table and so void its policy.
  - Fault-injection: packages/lagrange_platform/lib/lagrange/tenancy/export.ex -- `repo(_resource, :read)` returned `Lagrange.Resource.repo()`
  - Caught-by: packages/lagrange_platform/test/lagrange/platform_row_level_security_test.exs:191 -- the export reads its records on the system repo and writes them through the platform repo
  - Fault-injection: packages/lagrange_platform/lib/lagrange/tenancy/export_run.ex -- `SetRowTenant` on `[:create]` only
  - Caught-by: packages/lagrange_platform/test/lagrange/platform_row_level_security_test.exs:201 -- the export's records are written for their own tenant, and read across tenants on the system role
- [x] 2.2 An atomic update or destroy outside a transaction sets its tenant. Verify: test keyed `platform/FR-078/S5`; oracle: the `:start` and `:record_part` updates land under forced policies with no tenant set beforehand.
  - Decided 2026-10-29: `RowLevelSecurity.put_atomic/2` gives such a write an after-action hook, which makes Ash run it in a transaction that `begin/2` opens with the tenant set. Ash honours the repo's `prefer_transaction_for_atomic_updates?/0` for updates only, not destroys, so the hook covers both.
  - Decided 2026-10-29: `RowLevelSecurity.put/2` is now called from lagrange_platform, so its `own-package` row leaves lagrange_resource's `surface.baseline`; `put_atomic/2` joins the API snapshot.
  - Fault-injection: packages/lagrange_resource/lib/lagrange/resource/row_level_security.ex -- `put_atomic/2` never added the hook
  - Caught-by: packages/lagrange_platform/test/lagrange/platform_row_level_security_test.exs:201 -- the export's records are written for their own tenant, and read across tenants on the system role

## 3. Docs

- [x] 3.1 Unreleased CHANGELOG entries for the tenant data export and the switch, and the kit's usage rules. Verify: `mix precommit` passes. {no-behavior: docs}
  - Decided 2026-10-29: lagrange_resource has no CHANGELOG; its part of the switch is described in lagrange_platform's entry, the package products configure.
