## 1. Answers

- [x] 1.1 (`coding-loop/FR-1509`) `run` delivers a recorded answer of a waiting run before it holds the change on it; a run with no recorded answer still holds. Test: a decided ask and a `run --from` of its loop resume the task.
  Verify: `run_delivers_answer_test.exs` S1 and S2, written, not run (no-check lane).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- drop the `deliver_recorded/3` call in `Runner.go/5`.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/run_delivers_answer_test.exs -- `coding-loop/FR-1509/S1` (the run stays waiting and is held on).

## 2. Holds and waits

- [x] 2.1 (`coding-loop/FR-1510`) A memory hold's ask leads with the peak line and its fix; report-only findings never become the ask. Test: a step with a report finding and a memory overrun.
  Verify: `memory_test.exs` FR-1510/S1, written, not run (no-check lane).
  Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex -- join the report message before the peak line, as before.
  Caught-by: packages/gatehouse/test/gatehouse/memory_test.exs -- `coding-loop/FR-1510/S1` (message does not start with the peak).
- [x] 2.2 (`coding-loop/FR-1511`) A heavy-seat wait that runs out parks the loop `waiting` on the seat as an orchestrator item, resumed by the next tick or `run --from`. Test: a held seat past the wait.
  Verify: `seat_wait_test.exs` FR-1511/S1 (the hook ran its first half green), SCR-001 accepted.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- put `exit({:shutdown, 75})` back in `ran_out/4`.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/seat_wait_test.exs -- `coding-loop/FR-1511/S1` (the run exits instead of parking `waiting`).

## 3. Finishing

- [x] 3.1 (`coding-loop/FR-1541`) A `run --from` of a `finish_parked` loop lands the work its branch holds before it ends `converged`. Test: a parked finish with ticked tasks and a rerun that lands them.
  Verify: `finish_rerun_test.exs` FR-1541/S1, written, not run (no-check lane).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- drop the `archived_unlanded?/2` clause in `finish/3`.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/finish_rerun_test.exs -- `coding-loop/FR-1541/S1` (the rerun ends converged, unlanded).
- [x] 3.2 (`coding-loop/FR-1542`) A finish conflict only in generated files (`openspec/changes/archive/INDEX.tsv`, `openspec/specs/obligations.lock`) is resolved by regenerating them, with no repair turn. Test: two archives landing on one base.
  Verify: `finish_generated_conflict_test.exs` FR-1542/S1, written, not run (no-check lane).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/finish.ex -- return the findings from `Finish.conflict/2` without regenerating.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/finish_generated_conflict_test.exs -- `coding-loop/FR-1542/S1` (a `land_conflict` and a repair turn).
- [x] 3.3 (`coding-loop/FR-1543`) After the finish merges its base, a stale `loop.rehearsal` record is rehearsed again on the loop host before the landing prepush. Test: a base that changes `packages/lagrange_loop/lib`.
  Verify: `finish_rehearse_merged_test.exs` FR-1543/S1, written, not run (no-check lane).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- drop the `merged:` option from the runner's `Land.queued` call.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/finish_rehearse_merged_test.exs -- `coding-loop/FR-1543/S1` (a `land_red` on the stale record).
- [x] 3.4 (`coding-loop/FR-1544`) A repair turn whose commit changes no file is a failed repair round, and the next round's ask says so. Test: an empty repair commit.
  Verify: `empty_land_repair_test.exs` FR-1544/S1, written, not run (no-check lane). Scope: the landing repairs of `fix/6`; the finish-gate repair keeps FR-1506 (see the hand-back).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- drop `empty_repair(k)` from the findings in `fix/6`.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/empty_land_repair_test.exs -- `coding-loop/FR-1544/S1` (the park names no empty commit).
