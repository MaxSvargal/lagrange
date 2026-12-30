## 1. The queue and the lander

- [x] 1.1 Write `coding-loop/FR-155/S1`, `S2`, `S3` and `S5` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_queue_test.exs` over a fixture repository with two linked worktrees and a step-runner seam whose finish gate sleeps briefly and passes; red on `main`, where no queue exists. Then add `Gatehouse.OpenSpec.Land` with the queue of design D1, the lock of D2, the steps of D3 and `mix gatehouse.land enqueue|run|status`. Verify S1, S2, S3 and S5. Oracle: `git log --merges --format=%s BASE` lists `Land A` before `Land B`, and the seam's log shows no two finish gates overlapping; a lock created without `:exclusive` lets both runs land and fails S1.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/land/lock.ex -- the lock is written without `:exclusive`, and then the stale check ignores the start time
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/land_queue_test.exs -- S1 and S5 of `coding-loop/FR-155`
- [x] 1.3 Write `coding-loop/FR-155/S6` first in `packages/lagrange_loop/test/lagrange/loop/land_queue_test.exs`; red on `main`. Then make the runner's landing enqueue its branch and call `run`. Verify S6 and the existing landing tests of `coding-loop/FR-032`. Oracle: the merge order on the base is the lane's then the runner's; a runner that merges directly lands first and fails S6.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- the runner merges without enqueueing
  Caught-by: packages/lagrange_loop/test/lagrange/loop/land_queue_test.exs -- S6 of `coding-loop/FR-155`

## 4. Gates

- [x] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate land-every-lane-through-one-queue --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
