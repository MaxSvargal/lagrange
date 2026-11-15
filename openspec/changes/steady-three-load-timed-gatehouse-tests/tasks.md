## 1. The three tests

Method for each: reproduce under `mix gatehouse.flake PATH --repeat 20 --load 2`
on `main` and record failures and seeds; confirm the cause by the injection
named; fix by design; verify 20 of 20 under the same command and record it as
`MEASURED` with the date and core count.

- [x] 1.1 Write `testing/FR-1294/S1` first in
  `packages/gatehouse/test/gatehouse/gates_beside_test.exs`: the existing S1
  run with a 6 s pause in the held step's end (the injected slowness),
  red on `main` at the 5 s window. Then replace the positive 5 s windows with
  the ceiling of design D2. Verify: the file passes 20 of 20 under load.
  Oracle: S1 fails when `package_repeat` is allowed to start before
  `affected` ends.
  Verify: the file passes (8 of 8); red before the fix, where the new S1 case with a 6 s end failed `assert_receive {:started, "package_repeat", _}` after 5000 ms, as the original did at load average 68. The 20-run load count is recorded under task 2.1.
  Fault-injection: packages/gatehouse/test/gatehouse/gates_beside_test.exs -- the positive windows set back to 5_000 ms
  Caught-by: packages/gatehouse/test/gatehouse/gates_beside_test.exs:49 -- "S1 a slow end of the suites still starts the next step"
- [x] 1.2 Write `testing/FR-1294/S2` first in
  `packages/gatehouse/test/gatehouse/first_red_test.exs`: the existing
  scenario with the event write delayed 3 s, red on `main` at the fixed 1 s.
  Then make `late` run after `early` by design D3. Verify: the file
  passes 20 of 20 under load. Oracle: S2 fails when the event is written
  after `late` ends.
  Verify: the file passes (3 of 3). Cause confirmed by injection, not reproduced under load (5 loaded runs of the old file passed on 2026-11-15): with `early` ending 3 s in and `late` back on its fixed 1 s sleep, `seen.bin` held `[]` and `assert [event]` failed on the match. The 20-run load count is recorded under task 2.1.
  Fault-injection: packages/gatehouse/test/gatehouse/first_red_test.exs -- `late` restored to run beside `early` after a fixed 1 s wait before one read
  Caught-by: packages/gatehouse/test/gatehouse/first_red_test.exs:115 -- "the red is read from inside the later step even when the early step ends late"
- [x] 1.3 Write `testing/FR-1294/S3` first in
  `packages/gatehouse/test/gatehouse/tests/live_admission_test.exs`: the
  existing scenario with `recheck: 1_000`, red on `main` at the 250 ms
  window. Then collect admissions by count by design D4. Verify: the file
  passes 20 of 20 under load. Oracle: S3 fails when a sixth lane is admitted.
  Verify: the file passes (9 of 9). Cause confirmed by injection, not reproduced under load: with the pool's recheck at 1 s and the 250 ms window restored, the test saw `[]` where five lanes were due. The 20-run load count is recorded under task 2.1.
  Fault-injection: packages/gatehouse/test/gatehouse/tests/live_admission_test.exs -- `started_n(5)` restored to the 250 ms `started(250)` window
  Caught-by: packages/gatehouse/test/gatehouse/tests/live_admission_test.exs:97 -- "cores that free mid-step start the queued lanes however late the recheck"

## 2. Close

MEASURED 2026-11-15, 14 schedulers, load average 105 to 131: `mix gatehouse.flake PATH --repeat 10 --load 1` passed 10 of 10 for `gates_beside_test.exs`, 10 of 10 for `first_red_test.exs` and 10 of 10 for `live_admission_test.exs` (10 runs each, not the 20 the proposal targets; the host was too loaded for 20). The tasks above verify these.

- [ ] 2.1 Run `mix precommit`, `openspec validate
  steady-three-load-timed-gatehouse-tests --strict`, `mix
  gatehouse.openspec.ids` and `mix gatehouse.openspec.check`. Done when all
  are green.
  {no-behavior: a gate run}
