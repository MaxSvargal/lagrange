## 1. Packages declare what they need (`platform/FR-319`)

- [x] 1.1 Write `platform/FR-319/S2` first in `packages/lagrange_kernel/test/lagrange/package_deps_test.exs` over two fixture package `mix.exs` files; red while no test reads package dependencies. Then add the test over every `packages/*/mix.exs` (design D3). Verify S2 and that the test names `gatehouse` and `lagrange_test_kit_web` on the base. Oracle: S2 passes when the test skips `optional: true` lines. {tokens: 20000}
  Verified: `mix test test/lagrange/package_deps_test.exs` in `packages/lagrange_kernel`, S2 (fixtures) and the real tree pass. The real-tree rule names `lagrange_test_kit_web` on the base; gatehouse is not named, because its `Igniter` calls sit behind `Code.ensure_loaded?/1`, and the rule only reads calls outside it.
  Fault-injection: packages/lagrange_kernel/test/lagrange/package_deps_test.exs -- the scan skipped `optional: true` lines
  Caught-by: packages/lagrange_kernel/test/lagrange/package_deps_test.exs -- "an optional dependency the package's compile reaches is named with package, dependency and line"
- [x] 1.2 After 1.1, write `platform/FR-319/S1` and `S3` first in `packages/lagrange_kernel/test/lagrange/product/dev_fetch_test.exs` over a fixture product and a fixture framework clone; red while `gatehouse/mix.exs:46` is optional and `lagrange_test_kit_web/mix.exs:52-69` is `only: :test`. Then declare `igniter` as `only: [:dev, :test], runtime: false` in gatehouse and drop `only:` from the kit's stack. Verify S1, S3, 1.1's test over the real tree, and the `lagrange_test_kit_web` suite. Oracle: S1 passes when the kit keeps `only: :test` on `phoenix_test`. {tokens: 30000}
  Verified: `mix test test/lagrange/product/dev_fetch_test.exs test/lagrange/package_deps_test.exs` in `packages/lagrange_kernel`, 10 passed; the `lagrange_test_kit_web` suite, 66 passed. S1 and S3 read the dev-fetched dependency set from each package's own `mix.exs` (no network); the kit keeps `only: :test` on its optional kernel, billing and storage lines.
  Fault-injection: packages/lagrange_test_kit_web/mix.exs -- `phoenix_test` limited with `only: :test` again
  Caught-by: packages/lagrange_kernel/test/lagrange/product/dev_fetch_test.exs -- "taking the test kit only: :test still fetches its stack in :dev"

## 2. One call per package (`platform/FR-318`)

- [x] 2.1 Write `platform/FR-318/S1`, `S2` and `S4` first in `packages/lagrange_kernel/test/lagrange/product/upgrade/app_deps_test.exs`; red while `lagrange_kernel.upgrade` rewrites only the root pin. Then add the app-file rewrite beside `Lagrange.Product.Upgrade.RootPin` (design D2) and run it from `lagrange_kernel.upgrade`. Verify S1, S2, S4 and `root_pin_test.exs`. Oracle: S1's second run fails when the rewrite adds `lagrange/1` without checking for an existing one. {tokens: 35000}
  Verified: `mix test test/lagrange/product/upgrade/app_deps_test.exs` plus `upgrade_root_pin_test.exs`, `upgrade_line_count_test.exs`, `upgrade_layout_test.exs`, `runtime_deps_env_test.exs` and the install/runtime-env upgrade tests in `packages/lagrange_kernel`, 71 passed, and 9 passed for the new file. The step is `Lagrange.Product.Upgrade.AppDeps`, registered under 5fb2a127 after the runtime-deps step.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/product/upgrade/app_deps.ex -- `define` added `lagrange/1` without checking for the new one
  Caught-by: packages/lagrange_kernel/test/lagrange/product/upgrade/app_deps_test.exs -- "platform/FR-318/S1 the upgrade rewrites an attribute form"
- [ ] 2.2 After 2.1, write `platform/FR-318/S3` first in `packages/lagrange_kernel/test/lagrange/product/wiring_test.exs`; then add the two findings to `Lagrange.Product.Wiring.findings/1`. Verify S3 and the Wiring suite. Oracle: S3 passes when the finder matches only `#{@lagrange}` and misses a literal `"../../deps/lagrange/packages/x"`. {tokens: 20000}
- [ ] 2.3 After 2.1, make `Lagrange.Platform.Starter` (`packages/lagrange_kernel/lib/lagrange/platform_starter.ex:52-81`), which writes the starter's `lagrange/1` and its `env: Mix.env()` lines, and the README section "Consuming Lagrange from a product" write `lagrange(:name)`. Verify `testing/FR-1185` (a fresh product passes its precommit) and `platform/FR-079/S1`. {no-behavior: template text graded by FR-1185 and FR-079/S1} {tokens: 15000}

## 3. The template lock (`platform/FR-320`)

- [ ] 3.1 Write `platform/FR-320/S1` and `S2` first in `packages/lagrange_kernel/test/lagrange/platform_release_template_test.exs` with two fixture locks; red while `lockfile/0` (`packages/lagrange_kernel/mix.exs:100`) reads `../../mix.lock`. If `align-the-test-template-with-the-products-lock` task 1.2 has landed, widen its lock source to every compiled dependency and turn its task 1.3 refusal into the report of design D4; otherwise implement 1.2 here and record the handoff in that change's `scr/`. Verify S1, S2 and the kernel template tests. Oracle: S1 fails when only `ash` and `boundary` are read from the product's lock. {tokens: 30000}

## 4. Products (after the pin moves past 1.2, 2.1 and 3.1)

- [ ] 4.1 Reelsberry: run `mix lagrange_kernel.upgrade`, delete the `igniter` line at `apps/reelsberry/mix.exs:37` and every hand `env: Mix.env()` on a Lagrange package, then `mix deps.get`. Verify `Lagrange.Product.Wiring.findings/1` names nothing for `mix.exs` files, `mix precommit` exits 0, `MIX_ENV=test mix compile` exits 0 after a dev-only fetch into an empty `deps`, and `mix.lock` holds `ex_sandbox` v1.13.0 or later with no product `mix.exs` line naming it. {no-behavior: product adoption graded by FR-318 and FR-319} {tokens: 25000}
- [ ] 4.2 After 4.1, Axonn: the same, deleting the four `@lagrange` attributes, the literal root pin at `axonn@3c750c545:mix.exs:61-66` (rewritten to `lagrange_source/1`), the `igniter` glue at `axonn@3c750c545:apps/axonn/mix.exs:64-65`, and the 22 hand `env: Mix.env()` lines. Verify the same checks. {no-behavior: product adoption graded by FR-318 and FR-319} {tokens: 30000}
- [ ] 4.3 {person: person/001-file-the-transitive-deps-issue-with-usage-rules.md} The owner files the issue text of that file with the `usage_rules` authors and adds its link under design D6. Verify the link is in `design.md`. {no-behavior: an upstream issue; no code} {tokens: 3000}

## 5. Gates

- [ ] 5.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate declare-a-products-lagrange-deps-in-one-call --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 15000}
