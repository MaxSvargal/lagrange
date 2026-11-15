## Why

On 2026-11-13 the loop host held about 90 task runs waiting on an ask
whose worktree was gone, and every `mix lagrange.loop answer RUN TEXT`
on one of them stopped with a `MatchError` instead of saying what was
missing. Two code paths remove a parked run's worktree although
`coding-loop/FR-026` says gc never touches a parked run: the watch marks
an orphaned loop `failed` and leaves its task runs waiting, and gc then
treats the loop as ended.

The answers given that day then hit two more faults. `answer` resumes
the run before it brings the base, so any crash after that point left
the run `running` with no process: 27 such runs were on the host, and
`answer` refuses a run that is not `waiting`, so none of them could be
answered again. And a base that moved while the run waited made the
answer park the run again on a base-conflict ask before any coder turn,
so the person's answer never reached the coder that could resolve the
conflict. Evidence and line numbers are in design.md.

## What Changes

- gc reads a loop as parked when any of its task runs is `waiting` or
  `stalled`, whatever the loop's outcome, and keeps its worktree and
  branches; `gc --dry-run` lists it as parked with the run and its ask.
- The watch's orphan rule still records `orphaned` and fails the loop,
  and leaves the waiting task runs and their worktree as they are.
- `answer` on a run whose worktree is missing adds the worktree back at
  the loop's recorded path from the run's branch; when the branch is
  gone, at the head the run parked on with the kept diff on top; when
  both are gone, from the loop's base, and the answer's prompt says the
  earlier work is gone.
- A task run left `running` with no process behind it (27 on the host
  on 2026-11-13) goes back to `waiting` with its ask, or to `failed`
  when it has none, at watch start and on each tick. `answer` records
  its OS pid so the watch can tell a live answer from a dead one.
- Every step of `answer` after the run resumed returns an error instead
  of raising; on any error the run goes back to `waiting` with its ask
  and `answer` exits 1 with one line naming the step.
- A base conflict on an answer no longer parks the run before the
  coder sees the answer: the answer's turn gets the merge in progress
  (or the kept diff with conflict markers) and the conflicted paths.
  The run parks with the same base-conflict ask only when that turn
  leaves the conflict unresolved.

## Non-Goals

- Sweeping rules for worktrees no store row names (`coding-loop/FR-352`,
  `FR-353`): SCR-002 of `keep-a-hosts-workspace-under-a-ceiling` covers
  them.
- Restarting orphaned code loops: `resume-a-loop-a-watch-restart-orphaned`
  owns that.
- The answer path's rule for repeated asks:
  `answer-the-loops-repeated-asks-by-rule` owns it; this change touches
  only how `answer` finds its worktree.
- Restoring the worktrees removed on 2026-11-13: once this lands, an
  answer re-creates them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-374` (gc and the orphan rule keep a
  parked run's worktree), `coding-loop/FR-375` (an answer re-creates a
  missing worktree), `coding-loop/FR-381` (a run whose process is gone
  does not stay running) and `coding-loop/FR-382` (the answer's turn
  resolves a base conflict); modifies `coding-loop/FR-253` so its
  conflict-parks rule covers a task's start only.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Gc` (which loops are parked),
  `Lagrange.Loop.Watch` (the orphan rule and a new reaper step),
  `Lagrange.Loop.Runner` (`answer/4`, `bring_base/3`, the answer
  prompt and the task switch), `Lagrange.Loop.Worktree` (add a
  worktree for an existing branch or ref), `Lagrange.Loop.Store.TaskRun`
  (no new state; the reaper uses `park` and `fault`).
- The one existing test of `coding-loop/FR-253/S3` for the answer case
  in `base_merge_test.exs` moves to `coding-loop/FR-382/S3` with its
  assertion turned around: it pins the behaviour this change replaces.

## Consumers

- RESHER: through `packages/lagrange_loop/lib/lagrange/loop/runner.ex`,
  `mix lagrange.loop answer` on its loop host continues a run whose
  worktree a sweep removed, and gc keeps the worktrees its waiting runs
  need.
  Cost: one read of the loop's task runs per gc, one `git worktree add`
  per answer whose worktree is missing, and one read of `running` task
  runs per watch tick.
  Escape hatch: `mix lagrange.loop run CHANGE --from RUN` starts a new
  run from the old branch, as today.
- Reelsberry, Axonn: the same.
  Cost: as for RESHER.
  Escape hatch: as for RESHER.
