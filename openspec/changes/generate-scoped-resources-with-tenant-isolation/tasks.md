## 1. The dependency

- [ ] 1.1 Write `platform/FR-251/S1` first in `packages/lagrange_gen/test/lagrange_gen/generated_dependencies_test.exs` (reads `LagrangeGen.dependencies/0` and `packages/lagrange_app/mix.exs`); red on the base. Then add the `lagrange_resource` entry to `LagrangeGen.dependencies/0` by design D2, add `{:lagrange_resource, path: "../lagrange_resource", only: :test}` to `packages/lagrange_gen/mix.exs`, and extend the vendoring in `lagrange_gen.new` and `lagrange_gen.upgrade` wherever `lagrange_app` is copied. Verify S1, `package_split_test.exs` and `lagrange_gen_install_test.exs`. Oracle: the entry's path is `vendor/lagrange_resource` and `lagrange_app/mix.exs` lists no `lagrange_resource`; a dependency added to `lagrange_app` instead fails the second assertion. {tokens: 40000}
  Verify: `mix test test/lagrange_gen/generated_dependencies_test.exs test/lagrange_gen/package_split_test.exs` passes in `packages/lagrange_gen`; on the base S1 fails (no entry).
  Fault-injection: packages/lagrange_gen/lib/lagrange_gen.ex -- the entry omitted from `dependencies/0`
  Caught-by: packages/lagrange_gen/test/lagrange_gen/generated_dependencies_test.exs -- "the scaffold lists lagrange_resource"

## 2. The template and the sample

- [ ] 2.1 Start only after `derive-row-security-from-tenant-isolation` is on main (`git merge-base --is-ancestor` its merge commit); otherwise stop and hand back. Write `platform/FR-250/S2` and `S3` first in `packages/lagrange_gen/test/lagrange_gen/scoped_isolation_test.exs` by design D3: render an organization plan, compile the generated domain, repo, stubs and resource under a unique namespace, run `AshPostgres.MigrationGenerator.generate/2` into a `tmp_dir`, read the snapshot and the migration; S3 removes the extension from the rendered source and expects the snapshot without the statement. Red on the base: the snapshot has no `lagrange_tenant_policy`. Then change `LagrangeGen.Resources.Scoped` by design D1. Verify S2, S3 and `scoped_build_test.exs`. Oracle: the snapshot's custom statements hold the policy SQL comparing `"organization_id"` to `current_setting('lagrange.tenant', true)`, and the migration's `down` drops it; a snapshot read that accepts any custom statement fails S3. {tokens: 80000}
  Verify: `scoped_isolation_test.exs` S2 and S3 and `scoped_build_test.exs` pass in `packages/lagrange_gen`; on the base S2 fails with no policy in the snapshot.
  Fault-injection: packages/lagrange_gen/lib/lagrange_gen/resources/scoped.ex -- `extensions: [Lagrange.Resource]` left out of the organization template
  Caught-by: packages/lagrange_gen/test/lagrange_gen/scoped_isolation_test.exs -- "the generated snapshot carries the policy"
- [ ] 2.2 Write `platform/FR-250/S1` and `S4` first (S1 in `scoped_isolation_test.exs`: the rendered text names the extension, `strategy :attribute`, `isolated?(:by_check)` and a non-blank reason, and the compiled resource passes the extension's verifiers; S4 in `scoped_build_test.exs`: an account resource has none of them). Red on the base for S1; S4 passes there. Verify S1 and S4. Oracle: the compiled resource's `Lagrange.Resource.Info`-readable `tenant_isolation` reports `:by_check`; a block with a blank reason fails the verifier and S1. {tokens: 25000}
  Verify: S1 and S4 pass; on the base S1 fails, S4 passes.
  Fault-injection: packages/lagrange_gen/lib/lagrange_gen/resources/scoped.ex -- the `reason` left blank in the block
  Caught-by: packages/lagrange_gen/test/lagrange_gen/scoped_isolation_test.exs -- "the template names the extension and the isolation"
- [ ] 2.3 Regenerate the organization goldens (`packages/lagrange_gen/test/golden/organizations.golden`, `subscriptions_organizations.golden`) with the suite's golden task and review the diff. {no-behavior: pinned output} Verify the diff holds only the extension option and the `tenant_isolation` block, and the `lagrange_gen` suite passes. {tokens: 15000}
  Verify: `mix test` in `packages/lagrange_gen` passes; `git diff --stat` on the goldens shows additions only.

## 3. Rules and gates

- [ ] 3.1 Update `packages/lagrange_gen/usage-rules.md` (the organization-scoped resource section): the resource carries `Lagrange.Resource` and a `tenant_isolation` block, the policy is created by `mix ash.codegen` and inert until the application turns the switch on, and the application depends on `lagrange_resource`. {no-behavior: documentation} Verify `mix precommit` passes its doc steps. {tokens: 8000}
  Verify: `mix precommit` exits 0 and the usage-rules check passes.
- [ ] 3.2 Run `mix gatehouse.openspec.id_next platform --peek` and confirm `platform/FR-250` and `FR-251` are still this change's (`FR-252` and `FR-253` were reserved with them and are unused), then `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate generate-scoped-resources-with-tenant-isolation --strict`. {no-behavior: gates} Verify each exits 0. {tokens: 8000}
  Verify: each command exits 0.
