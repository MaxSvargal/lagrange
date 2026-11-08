## 1. The picker

- [x] 1.1 Write `coding-loop/FR-235/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/skip_test.exs`; red on `main`. Then add `Tasks.pick/2` in `packages/lagrange_loop/lib/lagrange/loop/tasks.ex`, the skip step in `Runner` and the "Skipped:" lines in `Status` by design D1 to D3. Verify S1 to S3 and `task_picker_test.exs`. Oracle: dropping the attended test starts a run for 1.1; treating every named change as unlanded starts none after archive.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/tasks.ex -- replaced the attended test in skip_reason/2 with false
  Caught-by: packages/lagrange_loop/test/lagrange/loop/skip_test.exs -- "coding-loop/FR-235/S1 an attended task is skipped with its reason and the next task runs"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/tasks.ex -- replaced the File.dir? check in unlanded/2 with true
  Caught-by: packages/lagrange_loop/test/lagrange/loop/skip_test.exs -- "coding-loop/FR-235/S2 a task after an unlanded change is skipped, and runs once that change is archived"

## 2. Gates

- [x] 2.1 Run `mix precommit`, `mix openspec.check` and `openspec validate skip-the-tasks-a-loop-cannot-do --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
