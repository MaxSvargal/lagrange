# Tasks

Owner grants 20, 29 and 30 (2026-12-18) order this hotfix; see proposal.md for the measurements.

## 1. Land a fix in minutes

- [x] 1.1 `mix gatehouse.hotfix.land` runs in the test environment unless `MIX_ENV` names another, skips tests unless `--run-tests` or `--tests` asks, and runs the tree check before the push. Verify `landing/FR-008/S1` and `S2`: `mix test test/gatehouse/hotfix_land_env_test.exs test/gatehouse/hotfix_land_test.exs test/gatehouse/hotfix_land_gates_module_test.exs` in packages/gatehouse green. {tier: deep}
  Fault-injection: packages/gatehouse/lib/mix/tasks/gatehouse.hotfix.land.ex:27 -- removed the switch to the test environment; the compile step failed with "Compilation failed due to warnings while using the --warnings-as-errors option"
  Caught-by: packages/gatehouse/test/gatehouse/hotfix_land_env_test.exs:11 -- a product whose gate module names a test-only module lands from a shell with no MIX_ENV
- [x] 1.2 `mix gatehouse.passed precommit` reuses the newest passed ancestor's pass when only `openspec/`, `docs/` or `*.md` paths changed, else runs `mix gatehouse.run precommit --since ANCESTOR` from a checkout clean at the commit. Verify `testing/FR-9182/S1` to `S3`: `mix test test/gatehouse/passed_precommit_test.exs` in packages/gatehouse green. {tier: standard}
  Fault-injection: packages/gatehouse/lib/mix/tasks/gatehouse.passed.ex:100 -- dropped the passed-ancestor lookup from the chain; S2 and both S3 cases failed
  Caught-by: packages/gatehouse/test/gatehouse/passed_precommit_test.exs:116 -- only paths no compile or test reads changed since a passed ancestor: its pass stands
- [x] 1.3 `precommit --since REF` scopes the steps by the paths changed since REF. Verify `testing/FR-9182/S4`: `mix test test/gatehouse/gates_since_test.exs` in packages/gatehouse green. {tier: deep}
  Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex:1601 -- removed the since branch of the precommit run, so it scoped by the base diff only
  Caught-by: packages/gatehouse/test/gatehouse/gates_since_test.exs:140 -- a precommit since a ref runs only the steps whose paths changed since it
- [x] 1.4 The orchestrator skill names `mix gatehouse.hotfix.land` or `mix lagrange.ship` as the route of a fix, never a plain push: SKILL.md "Hotfixes" and references/tools.md. {no-behavior: skill text} {tier: mechanical}
