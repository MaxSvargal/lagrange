## 1. Stop a lane

- [ ] 1.1 Write `coding-loop/FR-152/S1` to `S6` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_stop_test.exs` over a fixture repository with a linked worktree and a `git` shim that records its argument lists; red on `main`. Then add `Gatehouse.OpenSpec.Lane.stop/2` and `mix gatehouse.lane.stop` by design D2, calling the held-and-clean test of `testing/FR-1060`. Verify S1 to S6. Oracle: S2 and S3 leave the worktree's file listing and the branch's sha unchanged, and no shim line holds `--force` or `-D`; a stop that passes `--force` removes the dirty file of S5.
  Fault-injection: the stop passes `--force` to `git worktree remove`, and then it skips the held test when the worktree is clean.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_stop_test.exs`.

## 2. The report

- [ ] 2.1 Write `coding-loop/FR-153/S2` and `S4` first in `packages/gatehouse/test/gatehouse/lane_report_test.exs` over a fixture repository with a linked worktree; red on `main`. Then add `Gatehouse.LaneReport` (place, git and verdict fields, notes, write by `rename`) and `mix gatehouse.lane.note` by design D3 and D4. Verify S2 and S4. Oracle: the notes read back in order with their kinds, and `git status --porcelain` in the worktree is empty after the writes; a report written to the worktree's top directory shows as untracked and fails S4.
  Fault-injection: the report path is taken from `git rev-parse --show-toplevel` instead of `--git-dir`, and then a note replaces the file's notes instead of appending.
  Caught-by: `packages/gatehouse/test/gatehouse/lane_report_test.exs`.
- [ ] 2.2 Write `coding-loop/FR-153/S1` and `S5` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_report_test.exs`; red on `main`. Then add `Gatehouse.OpenSpec.Lane.report/1` and `mix gatehouse.lane.report` by design D4, adding the task fields from `Gatehouse.OpenSpec.TaskLedger` and the id fields from `Gatehouse.OpenSpec.Ids`, each stamped with its head. Verify S1 and S5. Oracle: the JSON's head equals `git -C PATH rev-parse HEAD`, task 1.2 lists both missing lines, and the ids equal those `git diff` of the spec adds; ids read from the whole spec instead of the diff list existing ids and fail S5.
  Fault-injection: the ids are read from the whole spec file instead of the diff, and then a ticked task without `Caught-by:` is reported complete.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_report_test.exs`.
- [ ] 2.3 Write `coding-loop/FR-153/S3` first in `packages/gatehouse/test/mix/tasks/gatehouse_handback_test.exs` beside the hand-back's own tests; red until the hand-back writes. Then make `mix gatehouse.handback` write through `Gatehouse.LaneReport` on every exit, keeping the task and id fields. Verify S3 and the existing hand-back tests. Oracle: after a failed trial merge the file holds the head, `failed` and the first finding; a write placed only on the success path leaves no file and fails S3.
  Fault-injection: the write runs only when the hand-back passes.
  Caught-by: `packages/gatehouse/test/mix/tasks/gatehouse_handback_test.exs`.

## 3. The skills

- [ ] 3.1 Write `coding-loop/FR-154/S1` and `S2` first in `packages/gatehouse_openspec/test/claude_plugin/lane_commands_skill_test.exs`; red on `main`. Then rewrite step 3 of "Start lanes" and the removal in "Review a hand-back" of `lagrange-orchestrator/references/lanes.md`, the removal step of `lagrange-reviewer/references/landing.md`, and the notes rule in `lagrange-lane-protocol/SKILL.md` and `references/handback.md`. Verify S1, S2 and the `prompt_names` step of `mix precommit`. Oracle: removing any named command from the files fails the test, and a leftover `git worktree remove` line fails S1.
  Fault-injection: the `mix gatehouse.lane.stop` line is replaced by `git worktree remove`.
  Caught-by: `packages/gatehouse_openspec/test/claude_plugin/lane_commands_skill_test.exs`.
- [ ] 3.2 After the next orchestrated run of at least five lanes, count from the lane reports how many lanes ended with no hand-back in the final message and how many were resumed only for a report, and record both in the design's Measurements section with `MEASURED <date>`.
  {no-behavior: measurement only}

## 4. Gates

- [ ] 4.1 Run `mix gatehouse.openspec.id_next coding-loop --peek` and confirm `coding-loop/FR-152` to `FR-154` are still this change's, renumbering spec, contract and tasks if another change took one. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate start-and-hand-back-a-lane-by-command --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
