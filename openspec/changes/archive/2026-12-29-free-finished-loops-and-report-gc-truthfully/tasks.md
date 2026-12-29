## 1. gc

- [x] 1.1 Write `coding-loop/FR-510/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/gc_finished_loop_test.exs` over a fixture repository and loop store; S1 is red on the base, where a `waiting` loop is kept by its outcome. Then drop the outcome clause from `Gc.plan/3`'s sort (design D1) and write the attic ref before an unmerged branch goes (design D2). Verify S1 to S3 and the existing `coding-loop/FR-026` and `coding-loop/FR-374` scenarios. Oracle: keeping the outcome clause fails S1; deleting before the attic write loses the head and fails S2; reading parked from the outcome alone fails S3.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gc.ex:426 -- keep the outcome clause in the sort (not run: operator mode)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gc_finished_loop_test.exs -- "a waiting loop whose runs all converged loses its worktree and branch"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gc.ex:513 -- delete the branch without the attic write (not run: operator mode)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gc_finished_loop_test.exs -- "an unlanded branch head is kept in the attic before the branch goes"
- [x] 1.2 Write `coding-loop/FR-511/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/gc_report_test.exs`; S1 is red on the base, where gc prints `removed branch` for a checked-out branch. Then filter checked-out branches, return each step's result from `Gc.apply/2` and print from it with the exit code (design D3). Verify S1, S2 and `gc --dry-run` on the fixture. Oracle: printing from the plan instead of the results fails S2; stopping at the first failure leaves the other branch and fails S2.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gc.ex:488 -- offer a branch checked out in a kept worktree (not run: operator mode)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gc_report_test.exs -- "a branch checked out in a kept worktree is listed as kept"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gc.ex:252 -- delete branches regardless and print from the plan (not run: operator mode)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gc_report_test.exs -- "a refused removal is named with git's reason and the rest still goes"
- [x] 1.3 Write `coding-loop/FR-510/S4` first in `packages/lagrange_loop/test/lagrange/loop/gc_finished_loop_test.exs`: a branch that got commits after an earlier copy is archived under a second name, where gc refused it on every run and exited 1. Then choose the ref in `Gc.plan/3`. Verify S1 to S4. Oracle: taking the plain name always leaves the branch and fails S4.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gc.ex -- take the plain attic name always
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gc_finished_loop_test.exs -- "a branch that grew after an earlier copy keeps both heads and goes"

## 2. Gates

- [x] 2.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check`, `openspec validate free-finished-loops-and-report-gc-truthfully --strict` and `mix gatehouse.handback`. Verify that each exits 0. {no-behavior: gate runs} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
  Moved: `mix gatehouse.handback` refused this machine for its toolchain (exit 75); it runs in task 49.1 of `verify-finished-changes-on-their-hosts`.
- [x] 2.2 After the deploy, run `gc --dry-run` and `gc` on the loop host and record the disk freed and any `could not remove` lines against the proposal's Metric, with `MEASURED <date>`. {no-behavior: a measurement} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}
