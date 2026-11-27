## 1. Tags and the merged file (target: a product drops its own criterion formatter)

- [ ] 1.1 Write `testing/FR-1536/S1` to `S3` first in `packages/lagrange_test_kit/test/lagrange_test_kit/scenario_results_test.exs`, driving the formatter with `ExUnit` events as `scenario_report_test.exs` does and two processes for S3. Red on the base: no results file is written. Then add `scenario_tags:` and `scenario_results:` to `Gatehouse.Tests.Settings` and the read, merge and locked write to `ScenarioReport` (design D1, D2). Fault-injection plan: write the run's entries without reading the file; S1 loses A and fails. Second: keep the last result instead of the worst; S2 holds passed and fails. Third: write without the lock; S3 loses an entry in a repeat of 20 and fails. {tokens: 30000}
  Verify: `cd packages/lagrange_test_kit && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange_test_kit/scenario_results_test.exs test/lagrange_test_kit/scenario_report_test.exs` green.

## 2. Gates

- [ ] 2.1 Run `mix precommit` (Bash timeout 600000), `mix openspec.check` and `openspec validate keep-each-scenarios-latest-result-across-runs --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic}
