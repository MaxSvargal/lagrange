## Why

Train `land/train12-1124` (tip `552a28447`) went red on 178 at prepush step `loop.rehearsal` after an hour in the queue. One merged lane, `lane/lghost-1124` (commit `58a92eac3`, task 2.1 of `share-only-what-drifted-in-a-loop-host-converge`), changed `packages/lagrange_loop/lib/lagrange/loop/runner.ex`. The step then named every change of the whole range: `git log origin/main..origin/land/train12-1124` holds 121 commits and 104 `Change:` trailers, and the log ends `... 80 more lines in /home/gate/lane-gate/lagrange/_build/gatehouse/prepush-steps/1795503591921-1539390/loop.rehearsal.log` after 18 findings of the form `openspec/changes/split-the-core-from-the-agent-studio/rehearsal.txt is missing or rehearsed another tree of packages/lagrange_loop/lib than b3345518ba84127463fd7f12bc757e643fbe6635` (`~/orch/prepush-train12-1124.log:1560-1641`). The other merged branches (SCR edits, test kits, drafts, an ash bump) touch no accounting file, yet their changes were demanded too. The orchestrator split the train to land.

The cause is the `:all` branch of `names/4` (`ops/lib/loop_rehearsal.ex:244-246`): once any path of the range is an accounting file (`ops/lib/loop_rehearsal.ex:78 and :151-156`, `accounting?/1` at `:204-207`), it names every `Change:` trailer of `fork..HEAD` and every change directory the whole diff touches, whichever commit made them. `coding-loop/FR-390` already says the step fails only the lane's own changes, but a train is one range of many lanes, so "own" is the whole train.

## What Changes

- **`coding-loop/FR-834`: in prepush and landing (`--scope all`) the step demands a record only for the changes whose own commits in the range touch a loop accounting file.** The named set is the `Change:` trailers of those commits and the change directories those commits touch (drafts left out as before, `coding-loop/FR-246/S8`). Every other change the range names or touches goes into the one base note of `coding-loop/FR-390`, which fails nothing. A train that merges many lanes then needs rehearsals only for the lane that changed the accounting.
- `Ops.LoopRehearsal.pending/2` takes the same named set, so `mix lagrange.land` and the batch land rehearse the same changes the step demands (`coding-loop/FR-266`).

## Non-Goals

- No change to `--scope touched` (`rehearse-only-the-changes-a-lane-edits`, `coding-loop/FR-360/S3`, `S4`), to the precommit scope, or to what a rehearsal records or what makes it stale.
- No change to the open changes with no `rehearsal.txt` at all (`coding-loop/FR-608`): they stay in `pending/2` through `missing_records/1`.
- No change to when the step skips or what counts as an accounting file.

## Capabilities

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-834` narrows the set `coding-loop/FR-246` and `coding-loop/FR-390` name in prepush and landing.

## Impact

- `ops/lib/loop_rehearsal.ex` (`names/4` for `:all`, `judge/2`, `pending/2`, the base note) and tests under `ops/test`.
- Apps: ops.

## Assumptions

- A commit of a lane carries a `Change:` trailer (`mix gatehouse.openspec.task_commit` writes it), so the trailers of the commits that touch an accounting file name the changes that edit it.
- A merge commit is not itself a change: the lane commits it brings are in `fork..HEAD`, so `--no-merges` loses nothing.
