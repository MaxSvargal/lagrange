## 1. The read facade

- [x] 1.1 Write `platform/FR-249/S1` and `S6` first in `packages/lagrange_kernel/test/lagrange/tenant_read_transaction_test.exs` (`async: false`) over `TenantNote`, S1 under `LagrangeTestKit.RowLevelSecurity.enforced/3` with the switch on, S6 on a one-connection pool as `platform/FR-078/S4`'s test does; red on the base, where S1 returns no row. Then define the facade in `Lagrange.Platform.Repo` and route the read in `Lagrange.Resource.Preparations.SetTenantSetting` by design D1 to D3. Verify S1, S6 and `platform_row_level_security_test.exs`. Oracle: S1 returns exactly tenant A's rows and `ExUnit.CaptureLog` holds no "read outside a transaction" line; a facade that sets the tenant only when the connection has none fails S1's second read for tenant B after a read for A in the same test. {tokens: 50000}
  Fault-injection: packages/lagrange_kernel/lib/lagrange/platform_repo.ex -- the facade's `in_tenant/2` called `RowLevelSecurity.set/2` only when `current_setting('lagrange.tenant', true)` was empty
  Caught-by: packages/lagrange_kernel/test/lagrange/tenant_read_transaction_test.exs -- "a code interface read outside a transaction returns its tenant's rows only" (tenant B's read returned [])
  Fault-injection: packages/lagrange_kernel/lib/lagrange/platform_repo.ex -- the facade set the tenant with `set_config($1, $2, false)` (session-wide) instead of `RowLevelSecurity.set/2`
  Caught-by: packages/lagrange_kernel/test/lagrange/tenant_read_transaction_test.exs -- "the tenant a read set is gone on the connection's next checkout"

## 2. Every read path

- [x] 2.1 Write `platform/FR-249/S2` first in the same file, with a test fixture child of `TenantNote` and its test migration under `packages/lagrange_kernel/test/support/`; red until the facade covers `one/2` and `exists?/2`. Then complete the facade's read functions. Verify S2. Oracle: each of the four answers equals the answer with the switch off; a facade wrapping `all/2` only answers the count with 0 and fails S2. {tokens: 35000}
  Fault-injection: packages/lagrange_kernel/lib/lagrange/platform_repo.ex -- the facade wrapped `all/1,2` only and delegated `one/1,2` and `exists?/1,2` to the repo
  Caught-by: packages/lagrange_kernel/test/lagrange/tenant_read_transaction_test.exs -- "counts, a sum, existence and a loaded aggregate answer over the tenant's rows only" (count 0, sum nil, exists false)
- [x] 2.2 Write `platform/FR-249/S3` and `S4` first in the same file (a keyset-paged read, `Ash.stream!`, and a `Lagrange.Tenancy.Workers.TenantWorker` test worker run with `Oban.Testing.perform_job/3`). Verify S3 and S4 on the facade of 2.1, fixing what they find. Oracle: S3's pages hold every matching row of tenant A once; a facade that drops the context on the second page returns an empty second page and fails S3. {tokens: 35000}
  Fault-injection: packages/lagrange_kernel/lib/lagrange/platform_repo.ex -- the facade set the tenant on its first call in a process only (`unless Process.put(:fi_set, true)`), so a later page ran without it
  Caught-by: packages/lagrange_kernel/test/lagrange/tenant_read_transaction_test.exs -- "a text search paged by keyset and streamed holds every matching row of the tenant once" (the keyset stream held the first 3 of 7 rows; rechecked in 2.3 after the explicit paged read was dropped for the builder-word guard)
  Fault-injection: packages/lagrange_resource/lib/lagrange/resource/preparations/set_tenant_setting.ex -- the routing branch disabled (`false and function_exported?(...)`)
  Caught-by: packages/lagrange_kernel/test/lagrange/tenant_read_transaction_test.exs -- "a tenant worker's scoped perform reads its tenant's rows" (`{:ok, []}`)
- [x] 2.3 Write `platform/FR-249/S5` first in the same file, counting `BEGIN` through the repo's `[:query]` telemetry with the switch off. Verify S5 and S1 together. Oracle: with the switch off the read issues one query; a preparation that routes regardless of the switch fails S5. {tokens: 20000}
  Fault-injection: packages/lagrange_resource/lib/lagrange/resource/preparations/set_tenant_setting.ex -- `not RowLevelSecurity.enabled?() or` became `false or`, so the read routed with the switch off
  Caught-by: packages/lagrange_kernel/test/lagrange/tenant_read_transaction_test.exs -- "with the switch off a read issues its query and no BEGIN" (saw `begin`, `set_config`, the select and `commit`)

## 3. Cost and rules

- [x] 3.1 Measure a list read of 50 rows and an `Ash.count` on `TenantNote`, 200 runs each, with the switch off and on, on the local Postgres 17, and record the medians with `MEASURED <date>` in this change's design, Risks. {no-behavior: measurement} Verify the numbers are in design.md with the command that produced them. {tokens: 15000}
- [x] 3.2 Update the row-level security section of `packages/lagrange_kernel/usage-rules/tenancy.md`: a read outside a transaction runs in its tenant's transaction, `with_tenant/2` remains for raw queries and for a parent without the policy that aggregates over a tenant child. {no-behavior: documentation} Verify `mix precommit`. {tokens: 8000}
- [ ] 3.3 Run `mix precommit`, `mix openspec.check` and `openspec validate read-a-tenant-table-in-its-tenants-transaction --strict`. {no-behavior: gates} Verify each exits 0. {tokens: 8000}
