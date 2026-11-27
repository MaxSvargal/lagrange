## Context

`Ops.LoopRehearsal.judge/2` skips unless some path of the diff against the base is a loop accounting file (`runner.ex`, `prompt.ex`, `status.ex` or `agent/*` of `packages/lagrange_loop/lib/lagrange/loop/`). It then asks `names/4` for the changes to judge. For `:all` the answer is every `Change:` trailer of `fork..HEAD` plus every change directory any path of the diff touches. For a lane that is its own change. For a train that merges lanes it is every lane's changes.

## Evidence

MEASURED 2026-11-24 on 130.17.17.61 as dev2, in a worktree of `origin/main` 526adf831 and from `origin/land/train12-1124` (552a28447):

- The failure, from the dev2 copy of the gate log: `~/orch/prepush-train12-1124.log:1560-1641` shows `loop.rehearsal` as the one failing step, 29 steps skipped with `loop.rehearsal failed`, 18 findings printed and `... 80 more lines in /home/gate/lane-gate/lagrange/_build/gatehouse/prepush-steps/1795503591921-1539390/loop.rehearsal.log`, and the first line `first run (server-ajhrku.localdomain, load 85.11/48, 7 s)`. I did not read the 178 copy.
- The range: `git log origin/main..origin/land/train12-1124` counts 121 commits; their `Change:` trailers count 104 lines. The accounting commit is `58a92eac3` (`git show --stat`): `packages/lagrange_loop/lib/lagrange/loop/runner.ex`, `slot.ex`, `worktree.ex` and the change `share-only-what-drifted-in-a-loop-host-converge`. Its trailer is that one change.
- The code: `names(root, fork, paths, :all)` is `Enum.uniq(trailers(root, "#{fork}..HEAD") ++ changes_in(root, paths))` (`ops/lib/loop_rehearsal.ex:244-246`), independent of which commit touched the accounting file. `trailers/2` reads `git log` over the whole range (`:230-241`). `pending/2` reuses `names(..., :all)` (`:151-160`), so `mix lagrange.land` (`ops/lib/land.ex:125`) and the batch land (`ops/lib/land_batch.ex:319`) rehearse the same inflated set.
- Open changes searched, none covers prepush and landing: `rehearse-only-the-changes-a-lane-edits` (main, approved, `coding-loop/FR-360/S3`, `S4`) narrows `--scope touched` and its Non-Goals exclude `--scope all`, prepush and `mix lagrange.land`; `skip-draft-changes-in-the-loop-rehearsal` (archived 2026-11-17, `coding-loop/FR-246/S8`) drops drafts only; `derive-gate-records-on-the-proven-tree` (`coding-loop/FR-390`) says "directory the diff touches or that a trailer of the range names", which a train satisfies for every lane; `fix-five-loop-gaps-found-on-1120` (`coding-loop/FR-608`) is the missing-record rule this change leaves alone. `admit-trains-and-lane-worktrees-by-their-lock` (`origin/draft/autom-1124`) is about the readiness of a train worktree and names no rehearsal.
- `git grep -n "loop.rehearsal\|rehearsal.txt\|LoopRehearsal"` over the openspec changes of `origin/draft/*` and `origin/land/*` finds only `origin/land/claims-1122`, `speed-1121`, `train-1120c`, `train-1121L`, `train-1121L-1122` and `w1-overflow`, all copies of the changes above. No draft matches.

## Goals / Non-Goals

**Goals:** a train needs a rehearsal only for the lane that changed the accounting; the step run alone, in prepush and in the landing judge the same set.

**Non-Goals:** `--scope touched`, the precommit scope, `coding-loop/FR-608`.

## Decisions

### D1. The accounting commits decide who is named

At `:all` the step lists the commits of `fork..HEAD` that touch an accounting path: `git log --no-merges --format=%H fork..HEAD -- <the accounting paths>`. For each it takes the `Change:` trailers of the commit and the change directories of the paths the commit touches (`git show --no-renames --name-only --format= SHA`), through `changes_in/2`, so drafts are left out as before. Uncommitted paths of the working tree count the same way when one of them is an accounting file. The union is the named set; `verdict/2` and `{:error, ...}` for an empty set keep their text.

Alternative rejected: name only the trailers. A lane whose accounting commit has no trailer but edits `openspec/changes/c/` would then pass unseen; the directory rule keeps `coding-loop/FR-246/S1`.

Alternative rejected: skip the step in a train. The accounting lane still has to be rehearsed on the train's tree; the tree hash makes its record stale after any merge, which is the step's job.

### D2. Everyone else is a note

`base_note/2` already names the open changes outside the named set whose record holds another tree, without failing (`coding-loop/FR-390`). Changes the range names or touches but that are not in the named set fall into it with no new code: it lists `open(root) -- names`.

### D3. One set for the step and the land

`pending/2` builds its `named` part from the same function, so `mix lagrange.land` rehearses what the step demands and no more (plus `stale/1` and `missing_records/1` as `coding-loop/FR-608` says).

## Risks / Trade-offs

- A lane edits an accounting file in a commit that names no change and touches no change directory: the set is empty and the step fails with its existing "names no change" text, as today for one lane.
- A change whose commits do not touch the accounting but whose behaviour depends on it is no longer demanded; it was never rehearsed by a lane that did not edit the loop. The base note still names it.
