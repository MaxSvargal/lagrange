## 1. Characterize first

- [x] 1.1 Write `packages/lagrange_app/test/lagrange_app/naming_test.exs` for `names/1`, `domain/1` and `module/2` on the apps `my_app`, `shop2` and `a_b_c` (atom and string), asserting today's values. Verify it passes on `main`. {tokens: 15000}
  Fault-injection plan: return `Module.concat([prefix])` for `web:` in `names/1`; the test fails.
  Verify line: written in the no-check batch lane; the orchestrator's end-of-batch run executes `packages/lagrange_app/test/lagrange_app/naming_test.exs`.
  Fault-injection: packages/lagrange_app/lib/lagrange_app/naming.ex -- `web:` as `Module.concat([prefix])`
  Caught-by: packages/lagrange_app/test/lagrange_app/naming_test.exs -- `packages/lagrange_app/test/lagrange_app/naming_test.exs`.

## 2. Widen, then route

- [x] 2.1 Add the `prefix` and `accounts` keys and the `names()` type to `LagrangeApp.Naming.names/1` by design "Target interface", with their assertions in 1.1. Verify the `lagrange_app` tests and `mix gatehouse.api` in `packages/lagrange_app` (no snapshot change). {tokens: 15000}
  Fault-injection plan: make `accounts:` `MyApp.Account`; the new assertion fails.
  Verify line: written in the no-check batch lane; `api.snapshot` lists functions only, so the type leaves it unchanged; the tests run at the orchestrator's end-of-batch check.
  Fault-injection: packages/lagrange_app/lib/lagrange_app/naming.ex -- `accounts:` as `MyApp.Account`
  Caught-by: packages/lagrange_app/test/lagrange_app/naming_test.exs -- `packages/lagrange_app/test/lagrange_app/naming_test.exs`.
- [x] 2.2 Route the 10 web-module and prefix sites (`packages/lagrange_gen/lib/lagrange_gen/accounts.ex:398`, `:429-430`, `:494`, `packages/lagrange_gen/lib/lagrange_gen/accounts/members.ex:47`, `packages/lagrange_gen/lib/lagrange_gen/base.ex:89`, `:95`, `packages/lagrange_gen/lib/lagrange_gen/entitlements.ex:40`, `:55`, `packages/lagrange_gen/lib/mix/tasks/lagrange_gen.new.ex:45`) through `names/1`. Verify the `lagrange_gen` tests with the same counts as before, including `test/lagrange_gen/templates_test.exs`, which compares the 9 files under `test/golden/`, and `test/promoted/scaffold_generated_app_tests_on_the_kit/`. {tokens: 30000}
  Fault-injection plan: drop `"Web"` from the `web:` key; `lagrange_gen_test.exs` or a golden test fails.
  Verify line: written in the no-check batch lane; each site now reads `names(app).prefix` or `inspect(names(app).web)`, which spell the same text; the goldens run at the orchestrator's end-of-batch check.
  Fault-injection: packages/lagrange_app/lib/lagrange_app/naming.ex -- `web:` without `"Web"`
  Caught-by: packages/lagrange_gen/test/lagrange_gen/templates_test.exs -- `packages/lagrange_gen/test/lagrange_gen/templates_test.exs` and `packages/lagrange_app/test/lagrange_app/naming_test.exs`.
- [x] 2.3 Route the 6 qualified-module sites (`packages/lagrange_gen/lib/lagrange_gen/entitlements.ex:73`, `packages/lagrange_gen/lib/lagrange_gen/resources.ex:30`, `packages/lagrange_gen/lib/lagrange_gen/resources/scoped.ex:129`, `:167`, `packages/lagrange_gen/lib/lagrange_gen/traits.ex:367`, `packages/lagrange_app/lib/lagrange_app/probe.ex:79`) through `names/1`. Verify the `lagrange_gen` and `lagrange_app` tests with unchanged counts, and `git grep -n -E 'Macro\.camelize\((to_string\()?app' packages/lagrange_gen/lib packages/lagrange_app/lib` lists only `naming.ex` and `record_pages.ex`. {tokens: 25000}
  Fault-injection plan: make `prefix:` lower-case; `probe_test.exs`, `scoped_build_test.exs` or `traits_test.exs` fails.
  Verify line: the `git grep` lists only `naming.ex` and `record_pages.ex`; the tests run at the orchestrator's end-of-batch check (no-check batch lane).
  Fault-injection: packages/lagrange_app/lib/lagrange_app/naming.ex -- `prefix:` lower-case
  Caught-by: packages/lagrange_app/test/lagrange_app/naming_test.exs -- `packages/lagrange_app/test/lagrange_app/naming_test.exs`, `scoped_build_test.exs`, `traits_test.exs`.

## 3. Gates

- [x] 3.1 Run `mix precommit`, `mix gatehouse.openspec.check` and `openspec validate derive-every-generated-module-name-in-one-place --strict`. Verify all green; with `prove-a-refactor-keeps-behaviour` landed, `mix gatehouse.behaviour --base main` names no changed function. {no-behavior: gate runs} {tier: standard}
  Verified 2026-12-31 on main 1bc0df232e: `openspec validate derive-every-generated-module-name-in-one-place --strict` exit 0, `mix gatehouse.openspec.ids` exit 0 (0 collisions), `mix openspec.check` exit 0. The 2 test files this file names in `Caught-by:` pass. `MIX_ENV=test mix compile --warnings-as-errors` exit 0, `mix gatehouse.step source_rules,format` passed. `mix precommit` was not run in this lane (a lane may not run it): the recorded run is green on 2026-12-29 on tree d71db2f435ec, which holds this change. `mix gatehouse.behaviour` does not exist yet (`prove-a-refactor-keeps-behaviour` has not landed), so that clause does not apply. No `mix prepush`: the owner removed it as a condition on 10.12.2026, it runs on the server after a landing.
