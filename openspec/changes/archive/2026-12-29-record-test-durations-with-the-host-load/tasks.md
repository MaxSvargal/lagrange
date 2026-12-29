Approved by the operator on 2026-11-25 ("apply all the optimizations", answering the tests-research-1126 findings).

## 0. Baseline

- [x] 0.1 {no-behavior: measurement} On the Mac and on the dev1 seat, run `mix gatehouse.durations` and record the ten slowest rows, and read the start line and the `CPU over wall` line of the last full `affected` step; write them with `MEASURED <date>` and the load in `docs/agents/measurements.md`. Verify the rows are there. {tokens: 10000} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}

## 1. Factored samples (`testing/FR-1361`)

- [x] 1.1 Write `testing/FR-1361/S1` to `S3` first in `packages/gatehouse/test/gatehouse/tests/load_factor_test.exs` (`async: true`) over a temporary store, with the load given through `Gatehouse.Config.put_scoped/2` or the `:loadavg` override and `GATEHOUSE_SEAT_CPUS`; red on the base, where the median of raw times reads 110 s in S1. Then add the `{:at_load, value, factor}` sample, the factor reader and the normalised `typical/1` to `Gatehouse.Tests.Store` (design D1, D3, D4). Verify S1 to S3 and `durations_test.exs`, `prediction_test.exs`, `prediction_bound_test.exs`. Oracle: a factor not floored at 1 reads S1's third sample as 440 s and fails it; keeping unfactored samples beside factored ones fails S2. {tokens: 40000}
  Verified: 2026-11-26, S1 to S3 of load_factor_test.exs red on the base, now pass with durations, prediction, prediction_bound, serial_report, closure_mode, recorded_suites, boot_overhead, time_budget, risk_order. Only the file, test, lane and prediction tiers carry a factor: `:peak` (bytes), `:boot` and `:max_cases` stay raw.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/store.ex -- `load_factor/0` without the floor of 1
  Caught-by: packages/gatehouse/test/gatehouse/tests/load_factor_test.exs -- "a loaded sample counts at its work"
- [x] 1.2 After 1.1, have `Gatehouse.Tests.Recorder.record_times/4` and the `:lane` record of `Gatehouse.Tests.Lanes` write factored samples. Write one case first in `load_factor_test.exs` that runs the recorder over a fake file result at a scoped load of 32 on 16 CPUs and reads factor 2.0 back; red while the recorder writes integers. Verify that case, `serial_report_test.exs` and `closure_mode_test.exs`. Oracle: the factor read once at the step's start instead of the file's end gives 1.0 in the case. {tokens: 30000}
  Verified: 2026-11-26, the recorder case in load_factor_test.exs passes (was 1.0 while the recorder read no factor). The recorder reads the factor at each module's end, the largest per file; `record_lane` takes the default factor at the lane's end. The oracle's step-start read is not a separate case: the case sets the load for the recorder process only.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/store.ex -- retire dropped, so unfactored samples stay beside factored ones
  Caught-by: packages/gatehouse/test/gatehouse/tests/load_factor_test.exs -- "old samples give way to the first factored one"

## 2. The plan at today's load (`testing/FR-1362`)

- [x] 2.1 After 1.2, write `testing/FR-1362/S1` and `S2` first in `packages/gatehouse/test/gatehouse/tests/load_plan_test.exs` with the fake table of `step_queue_test.exs`; red while the line prints the unscaled wall and S2 names a miss. Then scale the start line's wall and the `testing/FR-1243` bound by the factor at the step's start, name it, and record `:prediction` rows with the lane's factor so `Prediction.ratio/2` and `misses/2` read the normalised actual (design D5). Verify S1, S2, `prediction_test.exs` and `step_queue_test.exs`. Oracle: scaling the items' predictions instead of the printed wall changes the cut and fails `step_queue_test.exs` S3. {tokens: 40000}
  Verified: 2026-11-26, S1 and S2 of load_plan_test.exs red on the base (S2 through `Lanes.prediction_lines/4`), now pass with prediction, prediction_bound, step_queue, long_pole_order, risk_order, small_item_merge, item_floor, lanes. The plan keeps typical times for the cut and the order; the start line, with a factor over 1 only, and `wall_bound/2` scale by the factor read at the step's start.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- `prediction_lines/4` compares the lane's raw actual time, not divided by its factor
  Caught-by: packages/gatehouse/test/gatehouse/tests/load_plan_test.exs -- "a slow lane on a loaded host is not a miss"

## 3. The report (`testing/FR-1364`)

- [x] 3.1 After 1.1, write `testing/FR-1364/S1` and `S2` first in `packages/gatehouse/test/mix/tasks/gatehouse_durations_load_test.exs`; red with no columns and no `--loaded`. Then add both to `Mix.Tasks.Gatehouse.Durations`. Verify S1, S2 and `durations_test.exs`. Oracle: `--loaded` over any sample above 2 lists S2's second row. {tokens: 20000}
  Verified: 2026-11-26, S1 and S2 of gatehouse_durations_load_test.exs pass (were red with no columns and no flag), with durations, prediction and serial_report.
  Fault-injection: packages/gatehouse/lib/mix/tasks/gatehouse.durations.ex -- `--loaded` keeps a row when any sample is above 2
  Caught-by: packages/gatehouse/test/mix/tasks/gatehouse_durations_load_test.exs -- "loaded rows are listed"

## 4. Docs and measure

- [x] 4.1 {no-behavior: docs} Describe the factor and `--loaded` in `docs/agents/testing-runs.md` beside the durations store. Verify `rg -n "\-\-loaded" docs/agents/testing-runs.md` finds it and `mix precommit` passes `doc_links`. {tokens: 5000}
  Verified: 2026-11-26, `rg -n -e '--loaded' docs/agents/testing-runs.md` finds it; doc_links runs in the final precommit.
- [x] 4.2 {no-behavior: measurement} After 2.1 reaches the dev1 seat, read three full `affected` steps: predicted work against `CPU over wall` times wall, and `mix gatehouse.durations --loaded`. Record them `MEASURED <date>` in `docs/agents/measurements.md` beside 0.1 and compare with proposal.md, Metric. {tokens: 15000} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}

## 5. Gates

- [x] 5.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate record-test-durations-with-the-host-load --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.