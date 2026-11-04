## 1. Report

- [ ] 1.1 Make `Gatehouse.Deprecations` read each `packages/*/mix.exs` as an AST, without evaluating it, and take the `description:` string of `project/0`; a description that starts with `Deprecated:` or `Compatibility package:` yields a finding that names the `mix.exs`, its line and either the passed `Removed after` date or that it has no removal date; verify `testing/FR-947/S1` and `S2`; oracle: routing `mix.exs` through the existing `String.contains?(source, "deprecated")` prefilter skips both fixtures, whose descriptions say `Compatibility package:` and `Deprecated:`.
- [ ] 1.2 Name `testing/FR-947` in the `Gatehouse.Deprecations` moduledoc; verify with `mix gatehouse.deprecations` at the repository root, which lists `packages/lagrange_platform/mix.exs` as having no removal date; oracle: a glob of `lib/**/*.ex` only, as today, lists neither package.

## 2. Upgrade

- [ ] 2.1 Add one step to `Lagrange.Product.Upgrade` over a replacement table (`lagrange_platform` to `lagrange_kernel`, `lagrange_billing`, `lagrange_storage` and `lagrange_resource`; `lagrange_fonts` to `lagrange_site`) that reads `mix.exs` and `apps/*/mix.exs`, adds each replacement the file does not list as a copy of the removed line with the name replaced in its atom and its `path:` expression, and drops the removed line; verify `platform/FR-125/S1` and `S2` over fixtures in axonn's `"#{@lagrange}/packages/<name>"` style and reelsberry's `lagrange("<name>")` style; oracle: adding every replacement without checking the list writes `lagrange_kernel` twice in S1.
- [ ] 2.2 Register the step in `Mix.Tasks.LagrangeKernel.Upgrade`'s table, keyed to the commit that lands 2.1, and describe it in the moduledoc; verify `platform/FR-125/S3`; oracle: a step that calls `File.write!` instead of returning the Igniter writes the file under `--dry-run`.

## 3. Products (attended)

- [ ] 3.1 Run `mix lagrange.upgrade` in axonn and reelsberry, merge each result to the product's `main`, then run `mix lagrange.canary`; verify the canary passes for both products with `lagrange_platform` still present; oracle: copying axonn's `"#{@lagrange}/packages/..."` line into reelsberry, which defines no `@lagrange`, fails reelsberry's compile.

## 4. Removal

- [ ] 4.1 Move `test/lagrange/tenancy/export_test.exs` and `test/mix/tasks/lagrange_tenancy_export_test.exs` from `lagrange_platform` to `lagrange_web_kit` at the same paths; verify `mix test` in `packages/lagrange_web_kit` runs both files green; oracle: dropping the billing participant from the moved export test's setup fails its JSONL assertion.
- [ ] 4.2 Replace each `import_config "../../lagrange_platform/config/config.exs"` in `lagrange_engine/config/test_with_platform.exs`, `lagrange_model_access/config/config.exs`, `lagrange_observability/config/config.exs` and `lagrange_web_kit/config/config.exs` with the kernel, billing and storage imports it held, and repoint the fixture path in `lagrange_kernel/test/lagrange/product/wiring_test.exs`; verify `mix test` in each of those packages; oracle: leaving out the storage import fails `lagrange_web_kit`'s export controller test on a missing object store.
- [ ] 4.3 Delete `packages/lagrange_platform` and `packages/lagrange_fonts` with their rows in `ops/layers.exs`, `ops/lib/package_tests.ex`, the quarantine test's `@dirs` and `ops/baselines/boundary_opt_outs.tsv`, then regenerate `docs/agents/codemap.md` with `mix gatehouse.codemap --write`; verify `mix lagrange.canary` passes and `git grep -n 'packages/lagrange_platform\|lagrange_fonts'` finds nothing outside `openspec/`; oracle: landing this before 3.1 reaches the products' `main` fails the canary at reelsberry's `deps.get`.

## 5. Gates

- [ ] 5.1 Run `mix precommit` and `openspec validate expire-compat-packages-in-one-change --strict`.
