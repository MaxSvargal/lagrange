## Why

On 2026-11-20 `mix gatehouse.handback` refused lanes that changed the
loop's accounting files with `loop.rehearsal` naming
`carry-a-finished-change-to-its-archive` and
`run-loop-checks-on-a-check-host`, changes those lanes never edited. The
orchestrator could not rehearse them in the lane: `mix lagrange.loop
rehearse` answered "no change directory", because the changes exist only
on the base.

The hand-back merges the base into a throwaway worktree without a commit
(`packages/gatehouse/lib/gatehouse/handback.ex:165`). At
`--scope touched` the step names the changes whose directory the
uncommitted diff touches (`ops/lib/loop_rehearsal.ex:230`), and in
that worktree the uncommitted diff is
exactly what the base brought in. So the step judges the base's changes
and, because it found some, skips the lane's own: a stale record of the
lane's change passes the hand-back unseen (reproduction in `design.md`).

## What Changes

- At `--scope touched` the `loop.rehearsal` step counts a change as
  touched only from the lane's side: an uncommitted edit counts only where
  the working tree also differs from the base, else the `Change:` trailers
  of the lane's own commits since its fork from the base name the changes.
- A change that differs only on the base side, as a base merged without a
  commit or a newer main merged into the lane brings it, is never judged.
- `coding-loop/FR-360` states the touched scope and gains `S3` and `S4`.

## Non-Goals

- No change to `--scope all`, to `prepush`, to `mix lagrange.land` or to
  the base note of `coding-loop/FR-390`.
- No change to what a rehearsal records or what makes it stale.
- No change to how `mix gatehouse.handback` merges the base.
- At `precommit` outside a merge the step keeps judging the commit being
  made (`coding-loop/FR-246/S5`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `landing`: `coding-loop/FR-360` defines which changes `--scope touched`
  judges.

## Impact

- `ops/lib/loop_rehearsal.ex` (`Ops.LoopRehearsal`, the `:touched` branch
  of `names/4`) and one new test file under `ops/test`.
- Apps: ops.

## Assumptions

- A lane's task commits carry a `Change:` trailer
  (`mix gatehouse.openspec.task_commit` writes it), so the trailers of the
  lane's commits name every change the lane implements.
