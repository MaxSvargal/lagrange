## 1. Find what names a table

- [ ] 1.1 List every persisted resource that takes `Lagrange.Resource.PlatformRepo` and every one that sets its repo another way, with `git grep`; record the list in design.md. Verify the list names each `table(` under `packages/*/lib` that a platform resource declares. {no-behavior: a recorded inventory} {tier: standard}
- [ ] 1.2 List every raw SQL string (`fragment(`, `execute(`, `Repo.query`, `Postgrex.query`) under `packages/*/lib` and `packages/*/priv/repo/migrations` that names a platform table or the literal `'public'`; record file and line in design.md. Verify the list holds `platform_release_database.ex:146` and `:149`. {no-behavior: a recorded inventory} {tier: standard}

## 2. The schema

- [ ] 2.1 Read `:table_schema` through the kernel's Config module and set `schema` in `Lagrange.Resource.PlatformRepo` (D2); write `platform/FR-245/S2` in `packages/lagrange_kernel/test/lagrange/platform_table_schema_test.exs`; verify S2 and `mix ash.codegen --check` (no snapshot change); oracle: a fragment that always sets `"public"` explicitly changes the snapshots and fails the codegen check. {tier: standard}
- [ ] 2.2 Run the platform's migration paths with `prefix:` and create the schema first (D3), and qualify each raw SQL row of 1.2 that runs in a migration; write `platform/FR-245/S1` in the same file over a database seeded with the product's five same-named tables; verify S1; oracle: an unprefixed run fails S1 on `relation "users" already exists`, and one unqualified `execute` writes to the product's table and fails S1's row check.
- [ ] 2.3 Refuse the split at migrate (D4); write `platform/FR-245/S3`; verify it; oracle: a check that reads only the named schema lets S3 create a second set of tables.

## 3. Setup and test helpers

- [ ] 3.1 Make `Lagrange.Platform.Release.Database` ownership and grant loops, and `mix lagrange.db.roles`, take the schema (D5), with `USAGE` on the schema for the application role; write `platform/FR-245/S4`'s write and cleanup half; verify it; oracle: loops left on `'public'` leave the schema's tables owned by the migrating role and S4's cleanup fails on `must be owner`.
- [ ] 3.2 Make `LagrangeTestKit.Database` cleanup, `TenantIsolation` and `RowLevelSecurity` read each resource's schema through `AshPostgres.DataLayer.Info.schema/1` (D5); write S4's isolation half; verify S4 and the kit's own suite; oracle: a helper that reads `pg_class` in `public` finds no tenant table and S4's proof is empty.
- [ ] 3.3 Document the key in the kernel's README and usage rules, and add it to the surface list (`testing/FR-055`); verify `mix precommit`'s `package_surface` step passes.

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate keep-platform-tables-apart-from-a-products --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
