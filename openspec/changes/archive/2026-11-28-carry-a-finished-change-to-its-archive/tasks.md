## 1. Start and finish

- [x] 1.1 Write `coding-loop/FR-610/S1` first in `packages/lagrange_loop/test/lagrange/loop/runner_from_test.exs`; it is red on the base, where the run records a loop and then fails on the missing ref. Then check each branch in `Runner.from/3` before the loop is recorded. Oracle: checking only the first named change passes a two-change case of the file whose second branch is missing. {tokens: 40000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/runner_from_test.exs` green.
  Fault-injection: checking only the first named change / Caught-by: the two-change case in `runner_from_test.exs`
- [x] 1.2 Write `coding-loop/FR-640/S1` first in `packages/lagrange_loop/test/lagrange/loop/runner_arrived_test.exs`; it is red on the base, where `arrived/2` archives ungraded. Then route `arrived/2` through `finish_change/3`. Oracle: grading only when `ArchiveReady.reasons/2` is empty archives a change whose gate stub fails. {tokens: 40000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/runner_arrived_test.exs` green.
  Fault-injection: grading only when `ArchiveReady.reasons/2` is empty skipped, archive straight away / Caught-by: `coding-loop/FR-640/S1`
- [x] 1.3 After 1.2, write `coding-loop/FR-641/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/finish_repair_test.exs`; both are red on the base, where a red finish gate returns `:waiting` with no ask. Then give agent-owned failures a repair turn in `finish_change/3` and park the rest through `park/4`. Oracle: counting repairs per task instead of per change gives a third round in S2. {tokens: 60000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/finish_repair_test.exs` green.
  Fault-injection: counting repairs per repair task instead of per change / Caught-by: `coding-loop/FR-641/S2` (a third round)
- [x] 1.4 Write `coding-loop/FR-642/S1` first in `packages/lagrange_loop/test/lagrange/loop/finish_archive_refused_test.exs` with a pre-commit hook that exits 1; it is red on the base, where `Git.run!` raises. Then commit with `Git.run/3` in `Finish.archive/3`, undo on error, and park in the runner. Oracle: undoing without `reset` leaves the archive staged and fails the clean-worktree assertion. {tokens: 40000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/finish_archive_refused_test.exs` green.
  Fault-injection: undoing without `reset` / Caught-by: the clean-worktree assertion of `coding-loop/FR-642/S1`

## 2. Findings at the check

- [x] 2.1 Write `coding-loop/FR-643/S1` first in `packages/lagrange_loop/test/lagrange/loop/check_build_output_test.exs`; it is red on the base. Then add the build-output finding to the task check and to `Finish.archive/3`. Oracle: matching `_build` only at the repository root passes S1. {tokens: 40000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/check_build_output_test.exs` green.
  Fault-injection: matching `_build` only at the repository root / Caught-by: `coding-loop/FR-643/S1`
- [x] 2.2 Write `coding-loop/FR-644/S1` first in `packages/lagrange_loop/test/lagrange/loop/check_unkeyed_scenarios_test.exs`; it is red on the base. Then read the delta scenario ids and the keyed tests with the reader `product_tests` uses, when the checked task is the change's last open one. Oracle: reading the main specs instead of the deltas reports neither id. {tokens: 50000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/check_unkeyed_scenarios_test.exs` green.
  Fault-injection: reading the main specs instead of the deltas / Caught-by: `coding-loop/FR-644/S1`

## 3. Preparation

- [x] 3.1 Write `coding-loop/FR-645/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/worktree_prepare_steps_test.exs`; both are red on the base. Then add `prepare:` to `Lagrange.Loop.Config` and append it to the steps and the key in `Worktree`. Oracle: running the steps before `compile` fails S1's order. {tokens: 40000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/worktree_prepare_steps_test.exs test/lagrange/loop/worktree_test.exs` green.
  Fault-injection: running `prepare:` before `compile` in `Worktree` steps / Caught-by: `coding-loop/FR-645/S1` order assertion

## 4. Gates

- [x] 4.1 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate carry-a-finished-change-to-its-archive --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic}
