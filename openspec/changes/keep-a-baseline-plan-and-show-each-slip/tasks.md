## 1. The baseline (`spec-process/FR-002`)

- [ ] 1.1 Write `spec-process/FR-002/S1` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/approve_baseline_test.exs` over a temp repository with a draft change and a forecast file; red on the base, where approval writes no baseline. Then make approval write `baseline:` from the forecast file (design D1, D2). {tokens: 30000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" nice -n 10 mix test test/gatehouse/open_spec/approve_baseline_test.exs test/gatehouse/open_spec/approve_test.exs --max-cases 2` green.
  Fault-injection plan: write the forecast's late end as the baseline end; S1 must fail on 2026-12-09. Write a baseline for an unplaced change at today; the unplaced case of S1 must fail.
- [ ] 1.2 After 1.1, write `spec-process/FR-002/S2` and `S3` first in `packages/gatehouse_openspec/test/mix/tasks/gatehouse_openspec_baseline_test.exs`; red on the base, where the task does not exist. Then add `gatehouse.openspec.baseline` with `--all`, the required `--reason`, the trailer and the actor refusal (design D3). {tokens: 30000}
  Verify: `cd packages/gatehouse_openspec && MIX_DEPS_PATH="$PWD/../../deps" nice -n 10 mix test test/mix/tasks/gatehouse_openspec_baseline_test.exs --max-cases 2` green.
  Fault-injection plan: drop the actor check; S3 must fail. Commit each change separately; S2 must fail on the commit count.

## 2. The slip (`coding-loop/FR-937`)

- [ ] 2.1 Write `coding-loop/FR-937/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/forecast_slip_test.exs` with a temp checkout, forecast files and the loop store; red on the base. Then add baseline and slip to the reported forecast, the cause order and the `slip:` item (design D4, D5). {tokens: 45000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_ENV=test nice -n 10 mix test test/lagrange/loop/forecast_slip_test.exs test/lagrange/loop/forecast_report_test.exs --max-cases 2` green.
  Fault-injection plan: test `rate` before `scope`; S1 must fail on the cause. Leave the item open after the slip falls; S3 must fail.

## 3. Gates

- [ ] 3.1 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate keep-a-baseline-plan-and-show-each-slip --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
