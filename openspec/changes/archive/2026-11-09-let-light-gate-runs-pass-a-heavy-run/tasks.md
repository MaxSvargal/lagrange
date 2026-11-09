## 1. The light run and the heavy count

- [x] 1.1 Write `testing/FR-935/S19` and `S20` first in `packages/gatehouse/test/gatehouse/heavy_run_test.exs` over real processes on test ports; all red on `main`, where a light run yields and the count is fixed. Then delete `Gatehouse.HeavyRun.yield/1`, `GATEHOUSE_HEAVY_YIELD`, the `before_step` of `Gatehouse.Gates.main/3` and the wait of `Gatehouse.Tests.Recorder.attach/0`, and add `GATEHOUSE_HEAVY_RUNS` seats by design D1 to D3. Verify the whole file. Oracle: a test suite and a `mix precommit` run to the end beside a held lock, and with a count of 2 two holders are in and a third waits.
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run.ex -- `runs/0` returned 1 for every value, and separately `Recorder.attach/0` took a heavy hold before returning; the first turned two S20 tests red and the second turned S19 red (16 of 19 passed), and the restored files passed 19 of 19.
  Caught-by: packages/gatehouse/test/gatehouse/heavy_run_test.exs -- "GATEHOUSE_HEAVY_RUNS=2 lets two heavy runs in and makes a third wait" and "a light run starts and a precommit finishes while a heavy run holds the machine".

## 2. The loop host

- [x] 2.1 Write `deployment/FR-257/S1` first in `packages/lagrange_host/test/loop_host_prepush_test.exs`, red with no setting. Then add `lagrange_loop_heavy_runs: 2`, `PREPUSH_HEAVY_RUNS` in `prepush.env.j2` and `--setenv=GATEHOUSE_HEAVY_RUNS` in `files/lagrange-prepush` by design D4. Verify the file. Oracle: the settings hold the count and the stubbed `mix prepush` sees `GATEHOUSE_HEAVY_RUNS=2`.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/templates/prepush.env.j2 -- the `PREPUSH_HEAVY_RUNS` line was deleted; the test file turned red (8 of 9 passed) and the restored template passed 9 of 9.
  Caught-by: packages/lagrange_host/test/loop_host_prepush_test.exs -- "the settings hold the heavy count and the prepush unit runs with it".

## 3. The doc

- [x] 3.1 Rewrite the heavy-run paragraph of `docs/agents/testing-runs.md` for the count and the light run, keeping its `(check: ...)` pointer. Verify `mix docs.rules`.
  {no-behavior: documentation}
