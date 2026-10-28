## 1. Deltas

- [x] 1.1 Recover the thirteen framework delta specs from the product's `8555da9cd^` and match each MODIFIED, REMOVED and RENAMED header to this tree's spec text. Verify: `openspec validate split-the-framework-into-its-own-repo` passes and every header names a requirement this tree holds.
  {no-behavior: spec text only; no code changes}
  Result: accounts, admin-console, assets, deployment, engine, metering, model-access, platform, tenancy, testing, verification, web-shell and webhooks. Every MODIFIED and REMOVED header matched as the cut copied it; `engine/FR-427`'s new title arrives through its RENAMED entry.
  Decision: `platform/FR-014` and `FR-015` say `lagrange_app`, `LagrangeApp`, `vendor/lagrange_app` and `vendor/lagrange_gen` where the product's delta still said `axonn_app`, `AxonnApp` and `vendor/axonn_*` (design D1). The product named ten capabilities; its commit also dropped verification, web-shell and webhooks deltas, all renames, so they land here too.

## 2. Graders

- [x] 2.1 Port `package_roles` (`platform/FR-011/S1` to `S3`) and `package_dependency_roles` (`S5`) to read this root and the product's apps by name. Verify: both pass; a library depending on a platform package or a product app fails both.
  Fault-injection: packages/lagrange_canvas/mix.exs -- added `{:lagrange_platform, path: "../lagrange_platform"}` and `{:axonn_web, path: ...}`
  Caught-by: ops/test/promoted/split_the_framework_into_its_own_repo/package_roles_test.exs -- "no installable package depends on a framework or platform package or a product app"
  Result: also caught by `package_dependency_roles_test.exs` and `package_tree_closed_test.exs`; an `sdk/` directory fails S1, and an `axonn_injected` package with no role fails S2.
  Decision: `platform/FR-011/S4` reads `Axonn.Design.Catalog`, so its grader stays in the product (design D3).
- [x] 2.2 Port `framework_out_of_apps` (`platform/FR-055/S1`) and `package_owns_its_data` (`S2`). Verify: both pass; a framework layer path under `apps/` and a package migration altering another package's table each fail one.
  Fault-injection: packages/lagrange_platform/priv/repo/migrations/29990101000000_injected.exs -- a migration altering `engine_runs`, which `lagrange_engine` owns
  Caught-by: ops/test/promoted/split_the_framework_into_its_own_repo/package_owns_its_data_test.exs -- "no package's migration touches a table another package's resource owns"
  Result: `"apps/axonn/lib/axonn/engine/"` in the framework list of `ops/layers.exs` failed `framework_out_of_apps_test.exs`. 229 package migration statements touch a resource's table; none crosses packages.
  Decision: S2 is checked between packages, since this tree has no app migrations (design D2).
- [x] 2.3 Port `package_tree_closed` (`platform/FR-056/S1`) and the package half of `package_names_no_repo_path` (`S2`). Verify: both pass; a path dependency outside `packages/` and an `"apps/..."` literal in a package's lib each fail one.
  Fault-injection: packages/lagrange_engine/lib/lagrange/engine/key.ex -- appended a module returning `"apps/axonn/lib"`
  Caught-by: ops/test/promoted/split_the_framework_into_its_own_repo/package_names_no_repo_path_test.exs -- "package source names no apps path"
  Result: the `axonn_web` path dependency of 2.1 also failed `package_tree_closed_test.exs`.
  Decision: the product half of S2 (a product module reads no package source by path) reads the product's apps and stays there.
- [x] 2.4 Port `framework_name` (`platform/FR-057/S1`, `S2`) and `package_names_no_product_app` (`S3`). Verify: they pass; an `axonn_` package, an `Axonn.` name and an `:axonn` atom in a package each fail one.
  Fault-injection: packages/lagrange_engine/lib/lagrange/engine/key.ex -- appended a module naming `Axonn.Design` and `:axonn`
  Caught-by: ops/test/promoted/split_the_framework_into_its_own_repo/framework_name_test.exs -- "no package source names a module in the product's namespaces"
  Result: the same edit failed `package_names_no_product_app_test.exs`; `packages/axonn_injected` failed "no Mix package or OTP app under packages starts with axonn_".
- [x] 2.5 Port `package_names_its_dependencies` (`platform/FR-067/S1`, `S2`). Verify: it passes; a lib naming a module of a package it does not depend on, or one defined under a test tree, fails it.
  Fault-injection: packages/lagrange_engine/lib/lagrange/engine/key_injected.ex -- a lib module calling `Lagrange.Engine.Test.Fixtures.y/0`, defined under `test/support`
  Caught-by: ops/test/promoted/split_the_framework_into_its_own_repo/package_names_its_dependencies_test.exs -- "no package's lib names a module defined under a package's test tree"
  Result: a call to `Lagrange.ModelAccess.Cli.run/0` from `lagrange_engine`'s lib, which does not depend on `lagrange_model_access`, failed S1.

## 3. Scenarios graded elsewhere

- [x] 3.1 Baseline the scenarios whose graders read the product. Verify: `mix openspec.check`'s scenario links step passes.
  {no-behavior: baseline rows only}
  Result: `platform/FR-011/S4` and `testing/FR-022/S4` to `S6` take rows in `ops/baselines/unlinked_scenarios.baseline`; the old `platform/FR-011/S1` to `S3` rows leave, since the new scenarios under those ids have tests.
  Decision: `testing/FR-022/S4` and `S5` grade `Ops.ProductTests`, which lives in the product's `ops/lib` and reads its apps; this tree has no such check, so its fixture test stays in the product (design D3).
  Result: archiving left 81 `ops/baselines/spec_refs.baseline` rows naming the old `Axonn.*` and `packages/axonn_*` names the deltas replaced; they leave, and the illustrative `x.ex` row follows its path to `packages/lagrange_engine`.
