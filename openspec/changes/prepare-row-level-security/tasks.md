## 1. Derive

- [ ] 1.1 Spark transformer emitting `custom_statements` for every tenant resource, `removed_with` children through the parent key. Verify: test keyed `platform/FR-078/S1`; oracle: the generated migration's SQL.
- [ ] 1.2 The switch and `mix lagrange.rls --enable|--disable`. Verify: tests keyed `platform/FR-078/S2`, `S3`; oracle: `pg_class.relrowsecurity` per table.

## 2. Set the tenant

- [ ] 2.1 Set the tenant at the start of each tenant action's transaction (`on_transaction_begin/1` or the transformer's `before_action`), and `with_tenant/2`, transaction-local only. Verify: test keyed `platform/FR-078/S4` through pgbouncer in transaction mode; oracle: NULL on the next checkout.
- [ ] 2.2 The system role and repo; purge, export and cross-tenant sweeps use it. Verify: test keyed `platform/FR-078/S5`; oracle: row counts per tenant.
- [ ] 2.3 `platform_db.yml` creates the system role and confirms the app role owns no tenant table. Verify: `mix host.converge --check` reports `changed=0` on a second run.
  - Verified 2026-10-29: no migrator role exists. `axonn-setup.service` runs `Release.setup()` (migrations) with the app's own credentials, so `axonn_app` (`roles/platform/defaults/main.yml:13`) owns every table today. This task therefore adds a migrator role, points `Release.setup()` at it, and transfers ownership of existing tables (`ALTER TABLE ... OWNER TO`) in one converge step, with the app role keeping DML grants; until then `FORCE` alone keeps policies on the owner's queries.

## 3. Gate

- [ ] 3.1 Policy coverage check. Verify: tests keyed `testing/FR-304/S1`, `S2`; oracle: the named table and policy.
- [ ] 3.2 The isolation helper enables RLS for its run. Verify: test keyed `testing/FR-304/S3`; oracle: the leaking fixture also fails when its query is raw SQL.
- [ ] 3.3 Usage rules: the switch, `with_tenant/2`, the system repo. Verify: `mix precommit` passes. {no-behavior: docs}
