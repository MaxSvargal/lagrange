## 1. The queue and the lander

- [ ] 1.1 Write `coding-loop/FR-155/S1`, `S2`, `S3` and `S5` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_queue_test.exs` over a fixture repository with two linked worktrees and a step-runner seam whose finish gate sleeps briefly and passes; red on `main`, where no queue exists. Then add `Gatehouse.OpenSpec.Land` with the queue of design D1, the lock of D2, the steps of D3 and `mix gatehouse.land enqueue|run|status`. Verify S1, S2, S3 and S5. Oracle: `git log --merges --format=%s BASE` lists `Land A` before `Land B`, and the seam's log shows no two finish gates overlapping; a lock created without `:exclusive` lets both runs land and fails S1.
  Fault-injection: the lock is written without `:exclusive`, and then the stale check ignores the start time.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/land_queue_test.exs`.
- [ ] 1.2 Write `coding-loop/FR-155/S4` first in the same file, with the seam failing A's trial merge; red until a failure returns the entry. Then return a failed entry, write its step and first finding through `Gatehouse.LaneReport`, and go on to the next. Verify S4. Oracle: A's report holds the step name and the finding, and B's merge is on the base; a lander that stops on the first failure leaves B queued and fails S4.
  Fault-injection: the lander stops the queue on a failed entry.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/land_queue_test.exs`.
- [ ] 1.3 Write `coding-loop/FR-155/S6` first in `packages/lagrange_loop/test/lagrange/loop/land_queue_test.exs`; red on `main`. Then make the runner's landing enqueue its branch and call `run`. Verify S6 and the existing landing tests of `coding-loop/FR-032`. Oracle: the merge order on the base is the lane's then the runner's; a runner that merges directly lands first and fails S6.
  Fault-injection: the runner merges without enqueueing.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/land_queue_test.exs`.

## 2. Upstream and push

- [ ] 2.1 Write `coding-loop/FR-156/S1` to `S6` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_upstream_test.exs` over a bare fixture remote, a refusing `pre-receive` hook for S6, and a `git` shim recording argument lists; red on `main`. Then add the fetch, fast-forward, divergence state, `resume` and the push gated by `land: [push: true]` by the requirement. Verify S1 to S6. Oracle: the remote's base sha after each scenario equals the expected one, and no recorded push holds `--force` or `--no-verify`; a push without the setting changes the remote in S4.
  Fault-injection: the push runs whenever a remote is set, and then a diverged base is merged instead of stopping.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/land_upstream_test.exs`.

## 3. Archive on landing

- [ ] 3.1 Write `coding-loop/FR-157/S1`, `S2` and `S4` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/land_archive_test.exs` over fixture changes with ticked and open tasks; red on `main`. Then add the archive step by design D4. Verify S1, S2 and S4. Oracle: `git ls-tree` of the merge holds the archived directory in S1 and the open one in S2; an archive run after the rebase leaves a merge without it when the rebase conflicts, and an archive regardless of tasks fails S2.
  Fault-injection: the task check is skipped, and then a refused archive is ignored and the code merged.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/land_archive_test.exs`.
- [ ] 3.2 Write `coding-loop/FR-157/S3` and `S5` first in the same file, with a review record fixture holding the person's accept for S3's second sweep; red on `main`. Then add the `critical` hold, the person queue item and `--archive-done [--dry-run]`. Verify S3 and S5. Oracle: the base's tree before the accept holds no archive for the critical change, and after the second sweep it does; a sweep that ignores blast radius archives in the first sweep.
  Fault-injection: the sweep archives a critical change without the accept.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/land_archive_test.exs`.

## 4. The push fast path

- [ ] 4.1 Write `gates/FR-003/S1` to `S5` first in `packages/gatehouse/test/gatehouse/prepush_verdict_test.exs` over a fixture project whose prepush steps are shims appending their names to a file, and a verdict written from a linked worktree; red on `main`. Then record a `prepush` verdict on every green prepush under the common git directory (moving the hand-back record there if needed, reading the old place once) and add the fast path of design D5. Verify S1 to S5 and the existing gate tests. Oracle: the shim file lists only the fast steps in S1 and every step in S2 to S5; a check that ignores untracked paths fails S2.
  Fault-injection: the cleanliness check ignores untracked files, and then the verdict is read from the worktree's own git directory.
  Caught-by: `packages/gatehouse/test/gatehouse/prepush_verdict_test.exs`.
- [ ] 4.2 Write `gates/FR-003/S6` first in `packages/gatehouse/test/mix/tasks/gatehouse_verdict_test.exs`; red on `main`. Then add `mix gatehouse.verdict`. Verify S6. Oracle: the three exit statuses are 0, 1 and 2; a command that exits 1 for a missing verdict fails the third.
  Fault-injection: a missing verdict exits 1.
  Caught-by: `packages/gatehouse/test/mix/tasks/gatehouse_verdict_test.exs`.

## 5. The split draft

- [ ] 5.1 Write `verification/FR-1113/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/split_draft_test.exs` over a fixture with a `bytes:` ceiling file; red on `main`. Then add `Gatehouse.OpenSpec.SplitDraft` by design D6 and call it after the lander's archive. Verify S1 to S3 and `mix gatehouse.openspec.ids` on the fixture. Oracle: the draft's metadata parses with `splits: widgets`, its requirement list is sorted by size, and the ceiling file's bytes are unchanged; a draft that ignores `splits:` fails S2.
  Fault-injection: the open-change check reads `depends_on` instead of `splits`.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/split_draft_test.exs`.
- [ ] 5.2 Add `splits: testing` to the `.openspec.yaml` of `split-the-testing-capability` and `split-the-gates-out-of-the-testing-capability` if their metadata may still be edited, else note the gap in this design. Verify `mix openspec.check`.
  {no-behavior: metadata only}

## 6. The skills and the count

- [ ] 6.1 Write the skill test first in `packages/gatehouse_openspec/test/claude_plugin/land_queue_skill_test.exs`: `lagrange-orchestrator/references/lanes.md` names `mix gatehouse.land enqueue` and `mix gatehouse.land run` and no manual merge line, and `lagrange-reviewer/references/landing.md` names `mix gatehouse.land status` before its manual steps. Then rewrite both files. Verify the test and the `prompt_names` step of `mix precommit`. After the first week of use, count full prepush runs per landed change from the verdict record and record it in the design's Measurements with `MEASURED <date>`.
  {no-behavior: skill text and a measurement; the plugin test guards the text}

## 7. Gates

- [ ] 7.1 Run `mix gatehouse.openspec.id_next coding-loop --peek`, `gates --peek` and `verification --peek` and confirm `coding-loop/FR-155` to `FR-157`, `gates/FR-003` and `verification/FR-1113` are still this change's, renumbering spec, contract and tasks if another change took one. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate land-every-lane-through-one-queue --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
