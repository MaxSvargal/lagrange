## 1. The floor and the disk bound

- [x] 1.1 Write `testing/FR-1057/S1`, `S2`, `S3` and `S4` first in `packages/gatehouse/test/gatehouse/disk_test.exs` through the `:free` seam (a reading in bytes, or `nil`), over a fixture gate that records whether a step ran; all four are red on `main`, where no check exists. Then add `Gatehouse.Disk` (`free/1`, `check/2`), the `disk` input of `Gatehouse.Budget.inputs/1`, the default floors and `GATEHOUSE_DISK_FLOOR` and `disk_floor_mb:` by design D1 and D2, and the check in `Gatehouse.Gates.run_gate/3` after `HeavyRun.hold/2` by design D3. Verify S1 to S4 and the existing `budget_test.exs` and `gates_test.exs`. Oracle: with the reading 100 MB under the floor the fixture's step-ran record is empty and the exit is 75; a check placed before the heavy lock passes S1 and fails the test that holds the lock and frees room before the lock is released.
  Fault-injection: the reading is made 100 MB under the floor through the `:free` seam, and a variant of `Gatehouse.Gates.run_gate/3` runs the check before the lock.
  Caught-by: `packages/gatehouse/test/gatehouse/disk_floor_test.exs`.
- [x] 1.2 Write `testing/FR-1057/S5` and `S6` first in the same file and in `packages/gatehouse/test/mix/tasks/gatehouse_disk_test.exs`: S5 asks `Gatehouse.Budget.plan/2` for a plan at 10 GiB free over an 8 GiB floor and expects two units, S6 runs `mix gatehouse.disk prepush` through the seam and expects exit 0 above the floor and 75 below it with the same `environment:` line a run prints. Then add the `disk-bound` and the `disk:lane` cost row by design D4 and `mix gatehouse.disk` by D2. Verify S5, S6 and the existing `budget_test.exs`. Oracle: a plan that ignores the disk returns the CPU bound and fails S5; a command that prints the line but exits 0 passes the line and fails the status.
  Fault-injection: `plan/2` drops the disk bound, and `mix gatehouse.disk` returns 0 below the floor.
  Caught-by: `packages/gatehouse/test/gatehouse/budget_disk_test.exs` and `packages/gatehouse/test/mix/tasks/gatehouse_disk_test.exs`.
- [ ] 1.3 Measure the floor's inputs again when the tree has changed enough to matter and, once `mix gatehouse.handback` exists, the whole footprint of one hand-back (`df` before and after, MEASURED with the date and the load), and set the `handback` floor in `Gatehouse.Disk` to 1.5 times it rounded up to a GiB, replacing the 2 GiB placeholder of design D1. Record the figures in the design's Measurements section.
  {no-behavior: measurement only}

## 2. The environment outcome

- [x] 2.1 Write `testing/FR-1059/S1`, `S2`, `S3`, `S4` and `S5` first in `packages/gatehouse/test/gatehouse/environment_test.exs` over fixture gates whose steps print the signatures: ENOSPC through the `:free` seam, a read-only directory made by `chmod 555`, and Docker down by a fake `docker` first on the `PATH` that exits 1; S4's step prints the ENOSPC text while the probe finds room, S5's gate has one failing code step and one ENVIRONMENT step. All five are red on `main`, where every one ends `FAILED`. Then add `Gatehouse.Environment` (signatures and probes), the `:environment` status in `Gatehouse.Result`, the `ENVIRONMENT` row and `skipped, <step> environment` in `Gatehouse.Gates.report/2` and `summary/1`, exit 75, and `"status":"environment"` in `--json` by design D5 and D6. Verify S1 to S5 and the existing `gates_test.exs` and `result_test.exs`. Oracle: the code failure of S5 still prints and the exit is still 75; a classifier on the signature alone passes S1 to S3 and fails S4; a classifier on the probe alone passes S1 to S3 and calls a step that merely failed on a tight disk environmental, which the S4 variant with no signature catches.
  Fault-injection: the classifier ignores the probe, and then ignores the signature.
  Caught-by: `packages/gatehouse/test/gatehouse/environment_test.exs`.
- [x] 2.2 Write a test in the same file that runs the fixture gate to an `environment` step and then reads `_build/<gate>.passed`, the catch ledger of `Gatehouse.Catches` and the memory rows of `Gatehouse.Memory`; all three must hold nothing for it. Red on `main`, where the status does not exist and a failed step is credited as a catch. Then make `record/4`, `Gatehouse.Catches.record/3` and `Gatehouse.Memory.record/2` skip the status by design D6. Verify the test and the existing `catches_test.exs` and `memory_test.exs`. Oracle: the three reads are empty after an `environment` run and non-empty after a `failed` run of the same gate, so a skip that is too wide fails the second.
  Fault-injection: `Gatehouse.Catches.record/3` credits an `environment` step.
  Caught-by: `packages/gatehouse/test/gatehouse/environment_test.exs`.
- [x] 2.3 Add the paragraph on the environment outcome to `docs/agents/gates.md` with `(check: packages/gatehouse/test/gatehouse/environment_test.exs)`, and a pointer to this change's Measurements section in `docs/agents/measurements.md`. Verify `mix precommit` keeps `docs.rules` and the bytes ceilings green.
  {no-behavior: documentation; no logic}

## 3. The loop does not repair a disk

- [x] 3.1 Write `testing/FR-1059/S6` first in `packages/lagrange_loop/test/lagrange/loop/gate_test.exs` and the runner's test: a gate run that exits 75 with an `environment:` line parses to a check with `environment: :disk` and no findings, and the runner ends the task `waiting` with an event naming the kind, with no repair counted. Red on `main`, where it parses to one finding, "the gate failed (exit 75) and named no finding". Then add the `environment` field to `Lagrange.Loop.Gate.parse/2` and the runner's reading of it by design D7, after reading the runner to confirm `waiting` fits and recording the choice in the design if it does not. Verify S6 and the existing gate and runner tests. Oracle: the repair counter after the run is unchanged and the outcome is `waiting`; a parse that keeps the one finding passes the exit code and fails the counter.
  Progress: done. `judge/8` in `runner.ex` parks the task `waiting` on `check.environment`, and S6 passes.
  Fault-injection: `parse/2` ignores the 75 and returns the generic finding.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/gate_test.exs`.
- [x] 3.2 Make `packages/gatehouse_openspec/priv/claude_plugin/scripts/precommit.sh` print the `environment:` line when `mix precommit` exits 75, and still block the commit, by design D7. Verify with its existing shell test and a case with a stub `mix` that exits 75. Oracle: the stub's output reaches the hook's message and the hook's own status is the blocking one; a script that lets the commit through on 75 fails the status check.
  Progress: `precommit.sh` runs the guard steps and blocks with status 2 on any non-zero, printing the step's output, so a 75 `environment:` line already reaches the message; the test in `packages/gatehouse_openspec/test/claude_plugin_test.exs` pins it.
  Fault-injection: the script returns 0 on 75.
  Caught-by: `packages/gatehouse_openspec/test/claude_plugin_test.exs`.

## 4. Pruning finished worktrees

- [x] 4.1 Write `testing/FR-1060/S1` to `S7` first in `packages/gatehouse/test/gatehouse/worktrees_test.exs` and `packages/gatehouse/test/mix/tasks/gatehouse_lanes_prune_test.exs` over fixture repositories with real linked worktrees: a lane landed by `--no-ff` merge and clean (S1), one with an untracked file (S2), one with a commit the base lacks (S3), one cut from the base with no commit (S4), `--dry-run` (S5), the main checkout and the current directory and a locked worktree (S6), and a worktree made unclean between the listing and the removal (S7). All red on `main`, where no task exists. Then add `Gatehouse.Worktrees` and `mix gatehouse.lanes.prune` by design D8, with the git calls in D8's order and `git worktree remove` never `--force` and `git branch -d` never `-D`. Verify S1 to S7. Oracle: the set of directories and branches left after each run equals the set the scenario names, and S5's tree is byte-identical (`git status`, `git worktree list`, `du`) before and after; an ancestor test without the first-parent test removes S4's lane, a `--force` removes S7's, and a `-D` deletes S3's branch.
  Fault-injection: the first-parent test was dropped (S4 caught it), `--force` was added to the remove (S7 caught it), and `-D` replaced `-d` (the cherry-picked lane test caught it).
  Caught-by: `packages/gatehouse/test/mix/tasks/gatehouse_lanes_prune_test.exs`.
- [ ] 4.2 Run `mix gatehouse.lanes.prune --dry-run` in the owner's checkout once the task exists, record the list and sizes in the design's Measurements section with `MEASURED <date>`, and check the list by hand against the lanes known to be merged. Verify no listed worktree holds a commit the base lacks.
  {no-behavior: measurement only}

- [ ] 4.3 Write `testing/FR-1060/S9` and `S10` first in `packages/gatehouse/test/mix/tasks/gatehouse_lanes_prune_test.exs`: S9 over a clean worktree whose head is on a remote branch the base does not hold, with no process cwd and no live lane process, S10 over a worktree with a live `claude -p` for its lane and another with an untracked file. Red until `Gatehouse.Worktrees.plan/1` judges a head on a remote branch as finished by design D8 step 2 (`scr/001`). Verify S1 to S10. Oracle: S9's worktree and nothing else is removed, and S10's two worktrees stay each with its reason; a plan that drops the process check removes S10's live lane.
  Fault-injection: the process-table check is dropped, and the remote-branch test is made always true.
  Caught-by: `packages/gatehouse/test/mix/tasks/gatehouse_lanes_prune_test.exs`.

## 5. The hand-back

- [ ] 5.1 After `hand-back-a-lane-after-a-trial-merge` has landed `mix gatehouse.handback`: write `testing/FR-1058/S1`, `S2` and `S3` first in `packages/gatehouse/test/mix/tasks/gatehouse_handback_disk_test.exs`: S1 reading under the floor through the seam leaves no throwaway worktree and no record, S2 filling mid-run through a fake step that prints the ENOSPC text with the probe failing leaves no record and removes the throwaway worktree, S3 reruns after room returns and records the verdict. Red until the hook-in, since the command does not check. Then add the precondition and the environment end to the command by design D6. Verify S1 to S3 and the command's own tests. Oracle: the verdict store holds nothing for the tree after S1 and S2, a verdict after S3, and `git worktree list` shows no throwaway in any of them; a command that records the red passes the exit status and fails the store.
  Progress: waits for `hand-back-a-lane-after-a-trial-merge` to land `mix gatehouse.handback`; `Gatehouse.Disk.status/2` and `Gatehouse.Worktrees` are ready for its hook-in.
  Fault-injection: the command records a `failed` verdict on an `environment` end, and skips the throwaway removal on that end.
  Caught-by: `packages/gatehouse/test/mix/tasks/gatehouse_handback_disk_test.exs`.

## 6. The orchestrator

- [x] 6.1 Write `testing/FR-1061/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/skill_disk_test.exs`: the test reads the shipped `lagrange-orchestrator/references/lanes.md` and `lagrange-reviewer/references/landing.md` and requires `mix gatehouse.lanes.prune` after a merge and `mix gatehouse.disk` before a lane. Red on `main`. Then add the sentences by design D9 and the prune to the landing step 6. Verify S1, S2 and the `prompt_names` step of `mix precommit`. Oracle: the test reads the files under `priv/claude_plugin/`, so a sentence added to a copy elsewhere fails it; removing either name from either file fails it.
  Fault-injection: the prune line is removed from `lanes.md`, and `mix gatehouse.disk` is removed from the lane-start line.
  Caught-by: `packages/gatehouse_openspec/test/gatehouse/open_spec/skill_disk_test.exs`.

## 7. Gates

- [x] 7.1 Run `mix gatehouse.openspec.id_next testing` and confirm `testing/FR-1057` to `FR-1061` are still free, renumbering the spec, the contract and the tasks if another change took any. Then run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate keep-lanes-from-filling-the-disk --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
