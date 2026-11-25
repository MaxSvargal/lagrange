Approved by the operator on 2026-11-25 ("apply all the optimizations", answering the tests-research-1126 findings).

## 1. Recording

- [ ] 1.1 Write `testing/FR-1510/S1` and `testing/FR-1511/S3` first in `packages/gatehouse/test/gatehouse/tests/recorder_zero_tests_test.exs` with a scratch project run under the recorder; both red on the base. Then record the skip (design D1) and the tier from `passed_parts` (D3). Verify both and the recorder's existing tests. Oracle: a skip recorded for a file that failed to load passes S1 and must fail the existing load-error test. {tokens: 35000}

## 2. Prediction

- [ ] 2.1 Write `testing/FR-1511/S1` and `S2` first in `packages/gatehouse/test/gatehouse/tests/prediction_own_times_test.exs`; red on the base. Then change `Prediction.fill/4` (D2) and the tier read in `affected_lanes/4` (D3). Verify both, `step_queue_test.exs` and `small_item_merge_test.exs`. Oracle: averaging the per-test rows instead of summing them predicts 50 s in S1. {tokens: 35000}

## 3. Measure

- [ ] 3.1 {no-behavior: measurement} After 2.1 reaches the check host, read two Lagrange narrow-diff and two Axonn full logs: zero-test files selected on a repeat, and predicted against run time of the machine-global items. Record them with `MEASURED <date>` in `docs/agents/measurements.md`. {tokens: 10000}

## 4. Gates

- [ ] 4.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate record-every-test-file-and-predict-from-its-own-times --strict`. Verify each exits 0. {tokens: 10000}
