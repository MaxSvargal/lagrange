## 1. The kit cases from config

- [x] 1.1 Write `testing/FR-1619/S1` to `S3` first in `packages/lagrange_test_kit/test/lagrange_test_kit/case_config_test.exs` over a fixture app under `test/support` (S3 through `Code.compile_string/1` in a child module); S1 and S3 are red today. Then read `Application.compile_env/3` in `LagrangeTestKit.DataCase.__using__/1` and `LagrangeTestKit.ConnCase.__using__/1`, merge the `use` options over it, add `import:` and `use:`, and raise on an unknown key (design D1). Verify the file and the existing `data_case` and `conn_case` tests of the package pass. {tokens: 40000}
  Fault-injection plan: packages/lagrange_test_kit/lib/lagrange_test_kit/data_case.ex -- the config is merged over the `use` options instead of under them: S2 fails because the second module takes the sandbox
  Oracle: a case that reads the config at run time with `Application.get_env/2` passes S1's sandbox check and fails S1's unqualified `from/2`, which only a compile-time import gives.
  Verify: case_config_test.exs 6 passed (red 0 of 6 on the base cases); the package suite 249 passed, 3 excluded. The cases now `use ExUnit.Case` themselves, so a test module can `use LagrangeTestKit.DataCase` directly and a wrapper still works (its children get the same setups through the proxy).
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/data_case.ex -- the config merged over the use options (Keyword.merge(use_opts, config))
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/case_config_test.exs -- "a use option wins over the same config key, and the other module is unchanged" (5 of 6 passed with the fault, 6 passed restored)

## 2. One start call

- [x] 2.1 Write `testing/FR-1620/S1` to `S3` first in `packages/lagrange_test_kit/test/lagrange_test_kit/start_config_test.exs`, running the fixture app's suite in a child `mix test` as `packages/lagrange_test_kit/test/lagrange_test_kit/async_default_test.exs` does, with `GIT_DIR` set in the child's env; S1 and S2 are red today. Then add `start/0` and the four steps to `start/1` (design D2). Verify the file and the package suite pass on the check host. {tokens: 40000}
  Fault-injection plan: packages/lagrange_test_kit/lib/lagrange_test_kit.ex -- `max_cases` from `pool_size` overrides the command line: S2 fails with `max_cases` equal to the pool size; the mocks made lazily as before: S1 fails because the mock module is not loaded before the first test
  Oracle: a `start/0` that removes only `GIT_DIR` passes S1 and fails a case asserting each of the seven variables is unset.
  Verify: start_config_test.exs 4 passed (on the base 2 of 4 failed: S1 and the shares case; S2 passes on the base only because its config is empty there); the package suite 253 passed, 3 excluded. The fixture runs in a child VM (KitTest.ChildSuite: config, lib, helper and test files over the build's ERL_LIBS) because a Mix child prunes the code path of apps that are not deps.
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit.ex -- the pool size applied even when --max-cases is given
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/start_config_test.exs -- "the command line wins over the pool size" (3 of 4 passed with the fault)
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit.ex -- the Mox mocks not made before the first test (Ports.mock_all!/0 call removed)
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/start_config_test.exs -- "a one-line helper removes the hook's variables, excludes, sizes max_cases and mocks the port" (3 of 4 passed with the fault, 4 restored)

## 3. Derived suites with no product file

- [ ] 3.1 After `derive-a-products-tests-from-its-declarations` is on main, write `testing/FR-1621/S1` to `S3` first in `packages/lagrange_test_kit/test/lagrange_test_kit/mounted_derived_test.exs` over a fixture app with one domain and no test file, run in a child `mix test`; all red today. Then mount the suites from `start/0` (design D3). Verify the file passes and the fixture's run fails once the policy is removed. {after: 2.1} {tokens: 45000}
  Fault-injection plan: packages/lagrange_test_kit/lib/lagrange_test_kit.ex -- the hand-module check is skipped: S2 fails with each subject key run twice
  Oracle: a mount that defines the module after ExUnit starts running passes compile and fails S1 with zero examples run.
  Gap: the real S1 (constraint refusal and access cells reported, run fails once the policy is removed) cannot be run here: `Lagrange.Examples.Domain`, `Matrix` and `Routes` live in `packages/lagrange_resource/test_kit`, and `lagrange_resource` depends on `lagrange_test_kit` (`packages/lagrange_resource/mix.exs:68`), so the kit cannot depend back on them (design.md D3). The kit mounts them by name, only when loaded. `Routes` is not mounted: it needs `router:`, which the config of D3 does not name. Verify (stand-in suites only): `mix test mounted_derived_test.exs` 3 passed, red on base 2 of 3 (S3 passes there, nothing mounts); package suite 256 passed. Fault-injection: hand module check dropped, S2 fails (1 of 3). To close the gap: run S1 in `packages/lagrange_resource` with the real suites.

## 4. The fold rule

- [x] 4.1 Write `testing/FR-1622/S1` and `S2` first in `packages/lagrange_test_kit/test/mix/tasks/lagrange_test_kit.fold_test.exs` over a fixture product; red with no task. Then add `mix lagrange_test_kit.fold` (design D4) and the rule line in `packages/lagrange_test_kit/usage-rules.md`. Verify the file passes. {tokens: 30000}
  Fault-injection plan: packages/lagrange_test_kit/lib/mix/tasks/lagrange_test_kit.fold.ex -- the call count is per call instead of per file: S1 fails because `once/0`, called twice from one file, is listed
  Oracle: a task that compares bodies with names kept passes S1 and fails S2, whose helper differs from `errors_on/1` only in its argument name.
  Verify: `mix test test/mix/tasks/lagrange_test_kit.fold_test.exs` red before the task (0 of 2), 2 passed after; package suite run in 7.2.
  Fault-injection: call count per call instead of per file in `calls/1` of lagrange_test_kit.fold.ex: S1 failed (1 of 2) because `once/0` was listed. Oracle: variable names kept in `normalize/1`: S2 failed (1 of 2).
  Caught-by: packages/lagrange_test_kit/test/mix/tasks/lagrange_test_kit.fold_test.exs S1 and S2

## 5. The migration report

- [ ] 5.1 Write `testing/FR-1623/S1` and `S2` first in `packages/gatehouse/test/gatehouse/tests/migration_report_test.exs` over a fixture repository of two commits, with the flake and mutate runs stubbed through their existing `:runner` options; red with no task. Then add `mix gatehouse.migration_report` reading only the sources of design D5. Verify the file passes. {tokens: 45000}
  Fault-injection plan: packages/gatehouse/lib/mix/tasks/gatehouse.migration_report.ex -- seconds compared on the mean instead of the median of three runs: S1 fails when one base run is slowed; the mutant count read from the tip only: S2 fails with no extra survivor named
  Oracle: a report that compares only the totals passes the total row of S1 and fails its per-file verdict.
  Verify: `mix test test/gatehouse/tests/migration_report_test.exs` red before (0 of 4), 4 passed after; with `test_integrity_test.exs` 19 passed. Gap: `Gatehouse.Tests.Load.run/2` and `Gatehouse.Mutation.run/2` have no `:runner` option (grep of packages/gatehouse/lib finds `runner:` only in `review/mutants.ex`), so the new `MigrationReport.run/2` takes `measure:` and `mutants:` functions for the stubs. Not wired to the real sources: seconds come from the `Finished in` line of each of the three `mix test` runs of `Load.run`, not the durations store (the recorder needs a run file `Load` does not pass); tests are counted by `test "` lines; the real mutant source is not wired (no map from a test file to the modules it covers), so `mutants` is `-` unless `mutants:` is given. Fault-injection: mean instead of median: S1 fails (1 of 4); mutant count read from the tip only: the mutant test fails (1 of 4).
  Caught-by: packages/gatehouse/test/gatehouse/tests/migration_report_test.exs S1 and S2
- [x] 5.2 Write `testing/FR-1623/S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_train_migration_report_test.exs`, as `land_train_test.exs` builds a train; red today. Then hold a `migration: tests` change in `Gatehouse.OpenSpec.Land.Train` unless its last commit's `Migration-Report:` trailer names a green report of its tip tree. Verify the file and `land_train_test.exs` pass. {after: 5.1} {tokens: 30000}
  Fault-injection plan: packages/gatehouse_openspec/lib/gatehouse/open_spec/land/train.ex -- the trailer is checked for presence only: S3 fails when it names a red report
  Verify: `mix test land_train_migration_report_test.exs land_train_test.exs` in packages/gatehouse_openspec: red before (2 of 3 failed), 13 passed after. The report a change attaches is `openspec/changes/ID/migration.report`, committed alone in the last commit; the train checks the trailer hash, `result: green` and that `tip-tree:` is the parent tree of that commit (design D5 leaves the report's place open). Fault-injection: the trailer checked for presence only: the red/stale test fails (1 of 3).
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/land_train_migration_report_test.exs S3

## 6. The mechanical tier

- [x] 6.1 Write `coding-loop/FR-1952/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/mechanical_tier_test.exs`, as `models_test.exs` builds a launch; red today. Then parse `{tier: mechanical}` with the other task markers, add `mechanical: "sonnet"` to the `models:` defaults in `packages/lagrange_loop/lib/lagrange/loop/config.ex`, and pick the model at launch (design D6). Verify the file and `models_test.exs` pass. {tokens: 30000}
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/config.ex -- `mechanical:` falls back to `fallback:` instead of `"sonnet"`: S1 fails when `fallback:` is set to another model; the failure count is reset per session: S2 fails with the third turn on sonnet
  Verify: `mix test mechanical_tier_test.exs models_test.exs config_test.exs` in packages/lagrange_loop: red before (3 tests, 0 passed), 3 passed after, models_test and config_test 7 passed. Full suite 1369 of 1394 passed; the 25 failures are environment ones (path too long in a simulation test dir, sign-in home, dirty slot), none names the tier or the models.
  Fault-injection: `mechanical` falls to the fallback model: S1 and S2 fail; the repair count threshold `>= 2` instead of `>= 1`: S2 fails.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/mechanical_tier_test.exs S1 and S2

## 7. Docs and gates

- [x] 7.1 Name the config keys, `start/0`, `mix lagrange_test_kit.fold` and `mix gatehouse.migration_report` in `packages/lagrange_test_kit/usage-rules.md`, `packages/gatehouse/usage-rules.md` and the README surface tables, and replace the wrapper steps of `packages/lagrange_test_kit/guides/migrating-a-product.md` with the config block; each new rule line carries the `(check: NAME)` or `(advisory: REASON)` tag `step:rule_checks` asks for. Verify `mix gatehouse.step rule_checks` is green and the `kit_usage_rules` rule of `teach-a-product-agent-the-test-kit`, when on main, names none of them. {no-behavior: documentation} {tier: mechanical} {tokens: 15000}
  Verify: `mix gatehouse.step rule_checks` at the repo root printed "rule_checks: passed". The `kit_usage_rules` rule of `teach-a-product-agent-the-test-kit` is on main (archived 2026-12-01); `mix gatehouse.step source_rules` reports no `kit_usage_rules` finding for the kit surface (its only findings are `launch_window.ex:270` and `launch_window_test.exs:7`, both outside this change).
- [ ] 7.2 Move the fixed `start/1` arguments of the kit packages' test helpers to their `config/test.exs`, report them with `mix gatehouse.migration_report --base origin/main`, and keep only files the report passes. {after: 2.1} {tier: mechanical} {tokens: 20000}
  Fault-injection plan: packages/lagrange_test_kit/config/test.exs -- `repos:` left out: the package suite fails at its first sandbox test
- [ ] 7.3 Run the lane gate on the check host, `mix openspec.check`, `mix gatehouse.openspec.ids` and `openspec validate use-the-kit-cases-without-a-product-case --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: mechanical} {tokens: 8000}
