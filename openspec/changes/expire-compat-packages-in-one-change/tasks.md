## 1. Upgrade

- [x] 1.1 Add one step to `Lagrange.Product.Upgrade` over a replacement table (`lagrange_platform` to `lagrange_kernel`, `lagrange_billing`, `lagrange_storage` and `lagrange_resource`) that reads `mix.exs` and `apps/*/mix.exs`, adds each replacement the file does not list as a copy of the removed line with the name replaced in its atom and its `path:` expression, and drops the removed line; verify `platform/FR-125/S1` and `S2` over fixtures in axonn's `"#{@lagrange}/packages/<name>"` style and reelsberry's `lagrange("<name>")` style; oracle: adding every replacement without checking the list writes `lagrange_kernel` twice in S1.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/product/upgrade.ex -- dropped the `package not in listed` filter in replace_dep/2
  Caught-by: packages/lagrange_kernel/test/lagrange/product/upgrade_removed_packages_test.exs:58 -- "a product that lists the re-exported packages keeps one line of each and drops the removed one"
- [x] 1.2 Register the step in `Mix.Tasks.LagrangeKernel.Upgrade`'s table, keyed to the commit that lands 1.1, and describe it in the moduledoc; verify `platform/FR-125/S3`; oracle: a step that calls `File.write!` instead of returning the Igniter writes the file under `--dry-run`.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/product/upgrade.ex -- added a `File.write!` of the rewritten mix.exs before `Igniter.update_elixir_file/3` in replace_removed_packages/1
  Caught-by: packages/lagrange_kernel/test/lagrange/product/upgrade_removed_packages_test.exs:107 -- "a dry run of the kernel upgrade prints the dependency edit and writes no file"

## 2. Products

- [ ] 2.1 {person: person/001-run-mix-lagrange-upgrade-in-axonn.md} Run `mix lagrange.upgrade` in axonn and reelsberry, merge each result to the product's `main`, then run `mix lagrange.canary`; verify the canary passes for both products with `lagrange_platform` still present; oracle: copying axonn's `"#{@lagrange}/packages/..."` line into reelsberry, which defines no `@lagrange`, fails reelsberry's compile.
  Deferred: attended, and it edits and merges the axonn and reelsberry products, which this lane does not touch.

## 3. Removal

- [x] 3.1 Move `test/lagrange/tenancy/export_test.exs` and `test/mix/tasks/lagrange_tenancy_export_test.exs` from `lagrange_platform` to `lagrange_web_kit` at the same paths; verify `mix test` in `packages/lagrange_web_kit` runs both files green; oracle: dropping the billing participant from the moved export test's setup fails its JSONL assertion.
  {no-behavior: moves two test files unchanged; the stated oracle survives, see design.md}
- [x] 3.2 Replace each `import_config "../../lagrange_platform/config/config.exs"` in `lagrange_engine/config/test_with_platform.exs`, `lagrange_model_access/config/config.exs`, `lagrange_observability/config/config.exs` and `lagrange_web_kit/config/config.exs` with the kernel, billing and storage imports it held, and repoint the fixture path in `lagrange_kernel/test/lagrange/product/wiring_test.exs`; verify `mix test` in each of those packages; oracle: leaving out the storage import fails `lagrange_web_kit`'s export controller test on a missing object store.
  {no-behavior: each importer reads the same three config files as before; the stated oracle survives, see design.md}
- [ ] 3.3 Delete `packages/lagrange_platform` and `packages/lagrange_fonts` with their rows in `ops/layers.exs`, `ops/lib/package_tests.ex`, the quarantine test's `@dirs` and `ops/baselines/boundary_opt_outs.tsv`, then regenerate `docs/agents/codemap.md` with `mix gatehouse.codemap --write`; verify `mix lagrange.canary` passes and `git grep -n 'packages/lagrange_platform\|lagrange_fonts'` finds nothing outside `openspec/`; oracle: landing this before 2.1 reaches the products' `main` fails the canary at reelsberry's `deps.get`.
  Deferred: the deletion and the grep are done; `mix lagrange.canary` waits on 2.1, since reelsberry's `main` still names `lagrange_platform` and its `deps.get` fails until the upgraded `mix.exs` lands there. Do not merge this to `main` before then.
  Reverted on landing: the merge to `main` restored `packages/lagrange_platform` as a package with only `mix.exs`, config and docs, and its `ops/layers.exs` and codemap rows, because the canary refused the push while axonn and reelsberry name it. Delete it again once 2.1 lands in both products.

## 4. Gates

- [x] 4.1 Run `mix precommit` and `openspec validate expire-compat-packages-in-one-change --strict`.
