## Decisions

- **Spark transformer emits `custom_statements`.** ash_postgres already
  diffs `custom_statements` into `mix ash.codegen` migrations with `up` and
  `down`, so policies follow the resource with no hand-written migration.
  Alternatives rejected: a separate migration generator (a second source of
  truth); hand-written SQL per table (drifts).
- **One source of tenant tables.** The transformer reads the same
  declarations as `Lagrange.Tenancy.Content` and `Verifiers.TenantIsolation`,
  so a new tenant resource gets a purge step, an isolation check and a
  policy together, or the build fails.
- **Policy on, enforcement switched.** `CREATE POLICY` is inert until
  `ENABLE ROW LEVEL SECURITY`; generating the policy always and switching
  `ENABLE`/`FORCE` separately keeps migrations identical across products.
- **Transaction-local setting.** `set_config(name, value, true)` resets at
  commit or rollback, which is the only safe form under pgbouncer
  transaction pooling.
- **`current_setting('lagrange.tenant', true)`** returns NULL when unset, so
  an unset tenant matches no row rather than raising.

## Edge cases

| case | handling |
|---|---|
| Oban and system jobs with no tenant | a job that acts for one tenant sets it (`Lagrange.Tenant` in the job's args, as tenant workers already carry); a cross-tenant sweep runs on the system repo |
| migrations | run as the migrator role; `FORCE` keeps the policy on owner queries; data migrations that touch tenant rows use the system role |
| cross-tenant operator queries | the system repo, from named modules only, gated by the `ash_way` source rule |
| pooled connection leaks a setting | impossible by construction: only the transaction-local form exists, and a test checks a second checkout sees NULL |
| purge | `Lagrange.Tenancy.Purge` runs on the system repo; its tenant row is already gone, so no tenant setting could match |
| `removed_with` child without a tenant column | policy `USING (EXISTS (SELECT 1 FROM parent WHERE parent.id = child.parent_id))`, the parent's policy applying |
| a read outside any transaction | `with_tenant/2`; with RLS on, a bare read returns no rows and logs a warning naming the resource |

## Reuse record

- ash_postgres `custom_statements` and `mix ash.codegen`.
- `Lagrange.Tenancy.Content.resources/0`, `Lagrange.Resource.Info`.
- `AshPostgres.Repo.on_transaction_begin/1`, or a transformer-added
  `before_action` where the reason lacks the tenant.
- `LagrangeTestKit.TenantIsolation` (`testing/FR-296`).

## Enforcement

Tests keyed `platform/FR-078/S1`-`S5` and `testing/FR-304/S1`-`S3`.

## Risks / Trade-offs

- **A query on a tenant table without the tenant set returns nothing once
  RLS is on.** Mitigation: the isolation helper and the product suites run
  with RLS on before a product flips the switch; the warning names the
  resource.
- **Policy cost on large tables.** Mitigation: every `key` is already
  indexed for Ash's tenant filter; the `EXISTS` form uses the parent's
  primary key.
