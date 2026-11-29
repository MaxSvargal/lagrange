## 1. Payments read a test's configuration

- [x] 1.1 Route the eleven `Application.get_env` reads in `packages/lagrange_payments/lib` through `LagrangePayments.Config.get_env/2`, and add `test/config_test.exs` with the async provider test and the source test. Verify: `cd packages/lagrange_payments && mix test test/config_test.exs`. Oracle: `testing/FR-1464/S1` and `testing/FR-1464/S2` pass; with one read put back, S2 names it. {tokens: 40000}
  Fault-injection: packages/lagrange_payments/lib/lagrange_payments/providers/yookassa.ex -- `credentials/0` read `Application.get_env(:lagrange_payments, :yookassa, [])` again
  Caught-by: packages/lagrange_payments/test/config_test.exs -- S2 named "lib/lagrange_payments/providers/yookassa.ex:325", and both S1 tests failed
- [x] 1.2 Declare `lagrange_payments` with `env: Mix.env()` in `packages/lagrange_billing/mix.exs` and `packages/lagrange_hosting/mix.exs`, and add the kernel's `test/lagrange/runtime_deps_env_test.exs`. Verify: `cd packages/lagrange_kernel && mix test test/lagrange/runtime_deps_env_test.exs`, then the billing and hosting payment modules. Oracle: `testing/FR-1464/S3` passes, and reverting one declaration fails it naming that `mix.exs`. {tokens: 30000}
  Fault-injection: packages/lagrange_billing/mix.exs, packages/lagrange_hosting/mix.exs -- `lagrange_payments` declared without `env: Mix.env()`
  Caught-by: packages/lagrange_kernel/test/lagrange/runtime_deps_env_test.exs -- named "lagrange_billing/mix.exs:58 lagrange_payments" and "lagrange_hosting/mix.exs:79 lagrange_payments"
- [x] 1.3 Add the `mix lagrange_kernel.upgrade` step that adds `env: Mix.env()` to a product's runtime dependency, with `test/mix/tasks/runtime_dep_env_upgrade_test.exs`. Verify: `cd packages/lagrange_kernel && mix test test/mix/tasks/runtime_dep_env_upgrade_test.exs`. Oracle: `testing/FR-1464/S4` passes, and a second upgrade run changes nothing. {tokens: 30000}
  Fault-injection: packages/lagrange_kernel/lib/lagrange/product/upgrade.ex -- `env_in/1` appended `env:` to a declaration that already had it
  Caught-by: packages/lagrange_kernel/test/mix/tasks/runtime_dep_env_upgrade_test.exs -- S4 failed on the kernel line, which read "env: Mix.env(), env: Mix.env()"

## 2. A test lends itself to a running process

- [x] 2.1 Add `LagrangeTestKit.Owner.allow/2` with the `{:lent, pid}` row, read it in `lookup/0` and `walk/3`, release it in `close/1`, wait on a held row up to `:timeout`, and allow the process on each repo where the owner holds a sandbox connection (design D5). Add `test/lagrange_test_kit/owner_allow_test.exs`. Verify: `cd packages/lagrange_test_kit && mix test test/lagrange_test_kit/owner_allow_test.exs`. Oracle: `testing/FR-1465/S1` to `S4` pass, S4 fails when the sandbox allow is removed, and the existing Owner and Config tests still pass. {tokens: 50000}
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/owner.ex -- `allow/3` returned `:ok` without calling `allow_repo/3`
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/owner_allow_test.exs -- S4 failed with "DBConnection.OwnershipError) cannot find ownership process", 5/6 passed
- [x] 2.2 Name `Owner.allow/2` in the `put_env` hint of `LagrangeGen.TestHygiene` and in the test kit's usage rules, beside `with_config/2`. Verify: `cd packages/lagrange_gen && mix test test/mix/tasks/lagrange_gen.check_tests_test.exs` after adding a case there for a `put_env` line. Oracle: the printed hint names `LagrangeTestKit.Owner.allow/2`. {tokens: 10000}
  Implemented (2026-11-21): no `check_tests_test.exs` exists; the case is `test/lagrange_gen/test_hygiene_put_env_test.exs`, beside the other `TestHygiene.Check.findings/1` cases. `Owner.allow/2` is added to `LagrangeTestKit.surface/0` and the README table, since `package_surface` refuses a product test's call to an entry off the surface.
  Fault-injection: packages/lagrange_gen/lib/lagrange_gen/test_hygiene.ex -- the `put_env` hint without `LagrangeTestKit.Owner.allow/2`
  Caught-by: packages/lagrange_gen/test/lagrange_gen/test_hygiene_put_env_test.exs -- failed on `assert message =~ "LagrangeTestKit.Owner.allow/2"`

## 3. Gates

- [x] 3.1 Run `mix precommit` and fix what it reports. Verify: it exits 0. Oracle: the gate's own report. {no-behavior: gate runs} {tokens: 10000}
  Implemented (2026-11-21): `tree_guards` named two subject keys held by two tests each and the word "environment" over the kernel test tree's vocabulary ceiling of 1. The kernel tests take the bare scenario ids, and each second test of a scenario takes its own key.

## 4. Adoption

- [ ] 4.1 Axonn: add `env: Mix.env()` to `apps/axonn/mix.exs:98` (or take it from the upgrade). Replace `ameriabank_env.ex`, `ScriptedCli.node_global!/0` and the put-and-restore pairs in `fake_caddy_admin.ex`, `role_prompts.ex`, `variant_sweep_world.ex` and `payments_provider.ex` with `with_config/2` and `Owner.allow/2`, and delete each `Ecto.Adapters.SQL.Sandbox.allow/3` call beside a new `Owner.allow/2` call. Delete the `put_env` row at `ops/seams.exs:117-120`, and set the touched modules `async: true` where nothing else holds them serial. Verify: the touched test modules pass, scoped, and `mix lagrange_gen.check_tests` lists no `put_env` in them. Oracle: `git grep -n "put_env(:lagrange_" apps/*/test` is empty. {tokens: 80000}
- [ ] 4.2 Reelsberry: replace the YooKassa put-and-delete pairs in `apps/reelsberry_web/test/support/pipeline_fixtures.ex` and `apps/reelsberry/test/reelsberry/catalog/plans_test.exs` with `with_config/2`. Verify: those modules pass, scoped. Oracle: `git grep -n "put_env(:lagrange_payments" apps` is empty. {tokens: 20000}
