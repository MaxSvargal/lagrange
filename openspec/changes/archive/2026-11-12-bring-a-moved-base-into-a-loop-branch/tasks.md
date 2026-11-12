## 1. Base merge

- [x] 1.1 Write `coding-loop/FR-253/S1`..`S4` first in `packages/lagrange_loop/test/lagrange/loop/base_merge_test.exs`; S1, S2 and both S3 tests are red on `main`. Then add `bring_base/3` to `Runner` by design D1..D3, call it from `run_task/2` and `answer/4`, move `Watch`'s fetch to `Git.fetch_base/2`, and change the coder's stop rule by D4. Verify the file and the whole `lagrange_loop` suite pass.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- `bring_base/3` never merges (its skip condition always true)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/base_merge_test.exs -- "a base that moved during a task is merged before the next task's turn"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- `base_conflict/3` parks without the `reset --hard` to the pre-merge head
  Caught-by: packages/lagrange_loop/test/lagrange/loop/base_merge_test.exs -- "a base that conflicts parks the task with its paths and leaves the tree as it was"

## 2. Gates

- [x] 2.1 Run `mix precommit`, `mix openspec.check` and `openspec validate bring-a-moved-base-into-a-loop-branch --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
