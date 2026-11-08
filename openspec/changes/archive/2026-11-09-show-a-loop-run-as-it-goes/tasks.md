## 1. A short commit subject

- [x] 1.1 Write `coding-loop/FR-237/S1` first in `packages/gatehouse_openspec/test/task_commit_test.exs` and `S2` in `packages/lagrange_loop/test/lagrange/loop/progress_test.exs`; red on `main`. Then change `TaskCommit.message/3` by design D3. Verify both files. Oracle: restoring the 72-character cut fails S1 and S2.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/task_commit.ex -- changed `@text_limit 50` to `@text_limit 72`
  Caught-by: packages/gatehouse_openspec/test/task_commit_test.exs -- "the subject holds the task's first sentence cut at a word boundary"

## 2. A line per phase

- [x] 2.1 Write `coding-loop/FR-236/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/progress_test.exs`; red on `main`. Then add `Progress`, the `progress:` option and the `record/5` hook in `Runner`, the `title` of `task_started`, and the mix task's sink by design D1 and D2. Verify the file and `soft_limit_test.exs`. Oracle: dropping the hook in `record/5` leaves the sink empty and fails S1 and S2; a default sink that prints fails S3.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- removed the `progress(st, Progress.line(kind, data))` tap from record/5
  Caught-by: packages/lagrange_loop/test/lagrange/loop/progress_test.exs -- "coding-loop/FR-236/S1 a converging run prints a line per phase, the title cut"

## 3. Gates

- [x] 3.1 Run `mix precommit`, `mix openspec.check` and `openspec validate show-a-loop-run-as-it-goes --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
