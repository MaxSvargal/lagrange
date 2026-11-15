## 1. The queue and the lander

- [x] 1.1 Write `coding-loop/FR-155/S1`, `S2`, `S3` and `S5` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_queue_test.exs` over a fixture repository with two linked worktrees and a step-runner seam whose finish gate sleeps briefly and passes; red on `main`, where no queue exists. Then add `Gatehouse.OpenSpec.Land` with the queue of design D1, the lock of D2, the steps of D3 and `mix gatehouse.land enqueue|run|status`. Verify S1, S2, S3 and S5. Oracle: `git log --merges --format=%s BASE` lists `Land A` before `Land B`, and the seam's log shows no two finish gates overlapping; a lock created without `:exclusive` lets both runs land and fails S1.
  Fault-injection: the lock is written without `:exclusive`, and then the stale check ignores the start time.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/land_queue_test.exs`.
- [ ] 1.2 Write `coding-loop/FR-155/S4` first in the same file, with the seam failing A's trial merge; red until a failure returns the entry. Then return a failed entry, write its step and first finding through `Gatehouse.LaneReport`, and go on to the next. Verify S4. Oracle: A's report holds the step name and the finding, and B's merge is on the base; a lander that stops on the first failure leaves B queued and fails S4.
  Fault-injection: the lander stops the queue on a failed entry.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/land_queue_test.exs`.
- [x] 1.3 Write `coding-loop/FR-155/S6` first in `packages/lagrange_loop/test/lagrange/loop/land_queue_test.exs`; red on `main`. Then make the runner's landing enqueue its branch and call `run`. Verify S6 and the existing landing tests of `coding-loop/FR-032`. Oracle: the merge order on the base is the lane's then the runner's; a runner that merges directly lands first and fails S6.
  Fault-injection: the runner merges without enqueueing.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/land_queue_test.exs`.

## 2. Archive on landing

- [ ] 2.1 Write `coding-loop/FR-157/S1`, `S2` and `S4` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_archive_test.exs` over fixture changes with ticked and open tasks; red on `main`. Then add the archive step by design D4. Verify S1, S2 and S4. Oracle: `git ls-tree` of the merge holds the archived directory in S1 and the open one in S2; an archive run after the rebase leaves a merge without it when the rebase conflicts, and an archive regardless of tasks fails S2.
  Fault-injection: the task check is skipped, and then a refused archive is ignored and the code merged.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/land_archive_test.exs`.
- [ ] 2.2 Write `coding-loop/FR-157/S3` and `S5` first in the same file, with a review record fixture holding the person's accept for S3's second sweep; red on `main`. Then add the `critical` hold, the person queue item and `--archive-done [--dry-run]`. Verify S3 and S5. Oracle: the base's tree before the accept holds no archive for the critical change, and after the second sweep it does; a sweep that ignores blast radius archives in the first sweep.
  Fault-injection: the sweep archives a critical change without the accept.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/land_archive_test.exs`.

## 3. The skills

- [ ] 3.1 Write the skill test first in `packages/gatehouse_openspec/test/claude_plugin/land_queue_skill_test.exs`: `lagrange-orchestrator/references/lanes.md` names `mix gatehouse.land enqueue` and `mix gatehouse.land run` and no manual merge line, and `lagrange-reviewer/references/landing.md` names `mix gatehouse.land status` before its manual steps. Then rewrite both files. Verify the test and the `prompt_names` step of `mix precommit`.
  {no-behavior: skill text; the plugin test guards it}

## 4. Gates

- [ ] 4.1 Run `mix gatehouse.openspec.id_next coding-loop --peek` and confirm `coding-loop/FR-155` and `FR-157` are still this change's, renumbering spec, contract and tasks if another change took one. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate land-every-lane-through-one-queue --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
