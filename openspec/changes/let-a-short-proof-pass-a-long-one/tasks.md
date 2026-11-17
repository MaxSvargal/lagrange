## 1. Confirm the wait

- [x] 1.1 {no-behavior: a reading; its result edits design.md} On dev1, read the log of the 113 s RESHER prepush of 2026-11-16 and its queue ticket, and record in design.md, Evidence, which seat or queue it waited for and the labels its waiting lines named. Verify the Evidence names the seat. If it was not a host seat, stop and say so in the hand-back, since `testing/FR-1315` then aims at the wrong wait. {tokens: 8000}

## 2. Predict (`testing/FR-1314`)

- [ ] 2.1 After 1.1, write `testing/FR-1314/S1` and `S2` first in `packages/gatehouse/test/gatehouse/heavy_run_prediction_test.exs` over fixture tickets in a temporary queue directory; red with no prediction. Then read the prediction from ended tickets in `Gatehouse.HeavyRun.Queue` and print it in the waiting line (design D2). Verify S1, S2 and `heavy_queue_test.exs`. Oracle: counting the later exit 124 ticket gives 120 s instead of 113 s in S1. {tokens: 30000}
  Held: SCR-001, the prediction classifies no dev1 run as short (design.md, Evidence).

## 3. Short seats (`testing/FR-1315`)

- [ ] 3.1 After 2.1, write `testing/FR-1315/S1` to `S5` first in `packages/gatehouse/test/gatehouse/host_heavy_seat_test.exs` with held ports standing for the long runs and fixture tickets; S1 red on the base, where B waits. Then add `GATEHOUSE_HOST_SHORT_RUNS` and `GATEHOUSE_SHORT_RUN_SECONDS` to `Gatehouse.HeavyRun.Records` and the take path of `Gatehouse.HeavyRun`, with the overrun line (design D1, D3, D4). Verify S1 to S5 and the existing host seat tests. Oracle: letting a run with no prediction take the short seat fails S3. {tokens: 45000}
  Held: SCR-001.
- [ ] 3.2 After 3.1, add `lagrange_loop_host_short_runs` (default 1) and `lagrange_loop_host_short_run_seconds` (default 600) to `roles/loop_host/defaults/main.yml` and pass them in `tasks/heavy_queue.yml` beside `GATEHOUSE_HOST_HEAVY_RUNS`, only when the host bound is set; extend the role test that asserts the heavy queue environment. Verify that test and a second converge that changes nothing. Oracle: passing the short seats with no host bound sets them on a host whose runs take no host seat, which the role test refuses. {tokens: 25000}
  Held: SCR-001.

## 4. Measure

- [ ] 4.1 {no-behavior: measurement} After 3.2 reaches dev1, record for one week every prepush predicted under 600 s and its wait for a seat; oracle: no such run waits over 30 s while a short seat is free; `MEASURED <date>` in `docs/agents/measurements.md`. {tokens: 10000}

## 5. Gates

- [x] 5.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate let-a-short-proof-pass-a-long-one --strict`. Verify each exits 0. {tokens: 15000}
  Verified: each exits 0 on the tree of `stop-a-prepush-at-its-first-cheap-red` 4.1 (`id collisions: 0`, `openspec: clean`, the change valid). 2.1, 3.1 and 3.2 wait on SCR-001; 4.1 waits on 3.2 reaching dev1.
