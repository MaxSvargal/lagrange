Approved by the operator on 2026-11-25 ("apply all the optimizations", answering the tests-research-1126 findings).

## 1. Recording

- [x] 1.1 Write `testing/FR-1510/S1` and `testing/FR-1511/S3` first in `packages/gatehouse/test/gatehouse/tests/recorder_zero_tests_test.exs` with a scratch project run under the recorder; both red on the base. Then record the skip (design D1) and the tier from `passed_parts` (D3). Verify both and the recorder's existing tests. Oracle: a skip recorded for a file that failed to load passes S1 and must fail the existing load-error test. {tokens: 35000}
  Verified: 2026-11-26, FR-1510/S1 and FR-1511/S3 red on the base, now pass with the recorder's existing tests (recorded_suites, risk_order). The oracle's load-error case needs no test: a file that fails to load stops the run before the recorder writes, and a failed module is noted failed before the zero-test clause.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/recorder.ex -- the zero-test clause of `module_finished` dropped
  Caught-by: packages/gatehouse/test/gatehouse/tests/recorder_zero_tests_test.exs -- "a file with no test is recorded as skipped"

## 2. Prediction

- [x] 2.1 Write `testing/FR-1511/S1` and `S2` first in `packages/gatehouse/test/gatehouse/tests/prediction_own_times_test.exs`; red on the base. Then change `Prediction.fill/4` (D2) and the tier read in `affected_lanes/4` (D3). Verify both, `step_queue_test.exs` and `small_item_merge_test.exs`. Oracle: averaging the per-test rows instead of summing them predicts 50 s in S1. {tokens: 35000}
  Verified: 2026-11-26, FR-1511/S1 and S2 red on the base, now pass with step_queue, small_item_merge, prediction, prediction_bound, item_floor. A file predicted from its own times skips the `testing/FR-1303` bound, which would cap it at twice the directory's slowest file.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- `own_times/2` averages the per-test rows (50 s in S1)
  Caught-by: packages/gatehouse/test/gatehouse/tests/prediction_own_times_test.exs -- "per-test rows beat the median"

## 3. Measure

- [x] 3.1 {no-behavior: measurement} After 2.1 reaches the check host, read two Lagrange narrow-diff and two Axonn full logs: zero-test files selected on a repeat, and predicted against run time of the machine-global items. Record them with `MEASURED <date>` in `docs/agents/measurements.md`. {tokens: 10000} {tier: standard}
- [ ] 3.2 {no-behavior: measurement} Read the two Axonn full logs of 3.1 on Axonn's gate host: zero-test files selected on a repeat, and predicted against run time of the machine-global items. {later: docs/agents/measurements.md live check Axonn full-run logs on Axonn's gate host} {tokens: 5000} {tier: standard}

## 4. Gates

- [ ] 4.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate record-every-test-file-and-predict-from-its-own-times --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
