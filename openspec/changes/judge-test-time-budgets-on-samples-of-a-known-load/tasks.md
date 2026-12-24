## 1. Load with each sample (`testing/FR-1565`)

- [ ] 1.1 Write `testing/FR-1565/S1` to `S3` first in `packages/gatehouse/test/gatehouse/tests/time_budget_load_test.exs` (`async: true`, a temporary store with samples written through `Gatehouse.Tests.Store.record_duration/4`); S1 and S3 are red on the base, where every sample is judged. Then record the run's load factor with each sample in `Gatehouse.Tests.Store` and filter in `Gatehouse.Tests.TimeBudget.judge/2` (design D1 to D3). Verify S1 to S3 and the existing `time_budget_test.exs`. Fault-injection: count a sample with no factor as factor 1; S3 must report the file and fail. Second: skip the filter for a file whose budget is under 5 s; S1 (a 2000 ms budget) must report the file and fail. {tokens: 35000} {tier: standard}

## 2. Measure

- [ ] 2.1 {no-behavior: measurement} After 1.1 is on main and three trains ran, read each train prepush's `time_budget` row and its unjudged line; record them with `MEASURED <date>` in `docs/agents/measurements.md` beside design.md, Evidence. Verify each reports at most 50 files (proposal.md, Metric). {tokens: 8000} {tier: standard}

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate judge-test-time-budgets-on-samples-of-a-known-load --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
