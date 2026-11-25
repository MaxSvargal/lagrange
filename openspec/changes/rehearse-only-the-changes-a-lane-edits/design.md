## Context

`Ops.LoopRehearsal.judge/2` already computes the lane's side of the diff:
`Gatehouse.Base.changes/2` lists the paths where the working tree differs
from `Gatehouse.Base.fork/2`, and during a merge `fork/2` takes
`MERGE_HEAD` into account, so in the hand-back's throwaway the fork is the
base's head and the paths are the lane's edits alone. The `:touched`
branch of `names/4` ignores both: it reads `git diff --name-only HEAD`
plus untracked files, and only when that names no change directory does
it fall back to the `Change:` trailers of `fork..HEAD`.

`Gatehouse.Handback` merges the base with `git merge --no-commit --no-ff`,
so `git diff HEAD` there is what the base brought in.

Reproduction (scratch repository, `MIX_ENV=test mix run`, 2026-11-20):
`main` holds `runner.ex` and change `a`; branch `lane/a` changes
`runner.ex` and commits `a`'s record of that tree with `Change: a`; `main`
then adds change `b`; a detached worktree at `lane/a` merges `main` with
`--no-commit --no-ff`.

| case | `--scope touched` in the throwaway | `--scope all` | `--scope touched` in the lane |
|---|---|---|---|
| `a`'s record current | error, `rehearse b` | `:ok` | `:ok` |
| `a`'s record stale | error, `rehearse b` only | error, `rehearse a` | error, `rehearse a` |

The first row is the false red seen on the lanes; the second shows the
hand-back also misses the lane's own stale record.

## Goals / Non-Goals

**Goals:** `--scope touched` judges the lane's side only, in a lane, in a
lane mid-merge and in the hand-back's throwaway.

**Non-Goals:** `--scope all`, `pending/2`, the base note, the hand-back's
merge. See proposal.md.

## Decisions

- D1: the uncommitted paths that count are those also in the lane-side
  `paths` `judge/2` already holds (working tree against the fork). A path
  that equals the base's version after a merge drops out; a path both
  sides edited stays, because the lane did edit it. With no change
  directory left, the names come from the `Change:` trailers of
  `fork..HEAD`, as today; during a merge the fork is the base's head, so
  that range holds the lane's commits only.
  Enforcement: `ops/test/loop_rehearsal_lane_side_test.exs` grades
  `coding-loop/FR-360/S3` and `S4` over a real `git merge --no-commit`.
- D2 (alternative, not taken): touched = every change directory in the
  lane-side `paths`, plus the trailers. It reads simpler, but at
  `precommit` it judges every change the lane committed before, which
  `coding-loop/FR-246/S5` forbids (the guarded test
  `ops/test/loop_rehearsal_scope_test.exs` commits `x` and `y` on the lane
  and expects only `c`), and it names a change in a trailer-less merged
  commit that the test "a merged accounting change with no trailer
  anywhere still names no change" expects to be refused.
- D3 (alternative, not taken): read the uncommitted diff against
  `MERGE_HEAD` when it exists. It fixes the hand-back but keeps two
  definitions of the lane's side; D1 reuses the one `Base` already has.

Reuse record:
- `Gatehouse.Base.changes/2` and `Gatehouse.Base.fork/2`: adopted; they
  already give the lane-side paths and the merge-aware fork.
- `Ops.LoopRehearsal.changes_in/2` and `trailers/2`: adopted unchanged,
  draft filter included (`coding-loop/FR-246/S8`).
- `Gatehouse.Handback`: not changed; committing the trial merge would also
  fix the hand-back but moves every step's view of the trial tree.

## Risks / Trade-offs

- [A lane commit that edits a change directory without a `Change:`
  trailer is not named in the hand-back] → task commits carry the trailer
  (`mix gatehouse.openspec.task_commit`); `--scope all` at prepush and the
  landing still judges it.
- [A path whose lane edit is reverted to the base's content drops out] →
  the lane no longer changes it, so there is nothing of the lane's to
  rehearse.

## Forward review

### Related changes

`mix gatehouse.openspec.related "loop rehearsal touched scope lane own
changes base merge"`: `derive-gate-records-on-the-proven-tree` (approved)
adds `coding-loop/FR-390` (fail a lane only for its own changes) and
modifies `coding-loop/FR-246`; this change touches neither text and
states the touched scope in FR-360 instead, so the two deltas cannot
collide at archive. `rehearse-a-change-on-the-loop-host` and
`keep-rehearsal-runs-out-of-the-loop-database` change where and how a
rehearsal runs, not which changes the step names: no overlap.

### Options

Two-way door: one private function in `ops/lib/loop_rehearsal.ex`; a
revert restores today's set.

### Load and time budget

One set intersection over paths the step already lists; no new git call.

### Complexity

O(p) in the changed paths, today under a few hundred.

### Resource bounds

None started.

### Recursion and re-entry

None: the step runs once per gate.

### Failure and degraded mode

A wrong set shows as a named change in the step's line; the fix command
stays `mix lagrange.loop rehearse CHANGE`.

### Security and tenancy

n/a: a local gate over the repository's own files.

### Public interface

No new argument; `--scope touched` judges the lane's changes only.

### Observability

The step's report already carries `judged:`; the hand-back of a lane that
touches the loop names only its own changes.

### Second and third step

None planned.
