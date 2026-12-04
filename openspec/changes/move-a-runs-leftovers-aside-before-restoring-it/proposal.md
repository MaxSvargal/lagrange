## Why

On 2026-11-15 at 21:48, `mix lagrange.loop answer 04606475 continue` exited
1 after 43 s on dev1 (MEASURED 2026-11-15, the orchestrator's run on dev1).
The answer restores the diff kept under `refs/loop/04606475/2.1` before it
resumes the coder: `restore_kept/4` calls `Worktree.restore/2`
(`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1138`), and the overflow
path does the same with `:ok = Worktree.restore(st.worktree, ref)`
(`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2633`). `restore/2`
runs `git cherry-pick --no-commit` of the ref
(`packages/lagrange_loop/lib/lagrange/loop/worktree.ex:259`). That command
stopped on an untracked file in the stream worktree,
`packages/lagrange_kernel/test/lagrange/platform_table_schema_test.exs`,
whose content differed from the ref's copy: git refuses to overwrite an
untracked file. The orchestrator moved the file aside by hand and reran the
answer. On the overflow path the same refusal is a `MatchError`, and the
run dies instead of waiting.

A person who answers a parked task has done their part; a stray file the
loop itself left (a coder's session wrote it after the ref was kept, or a
crashed turn did) should not turn the answer into a hand job.

## What Changes

- **A restore moves aside what it would overwrite** (`coding-loop/FR-494`).
  Before `Worktree.restore/2` cherry-picks a kept ref, it lists the
  untracked files of the worktree that the ref's diff adds. A file with the
  same content as the ref's copy is removed. A file with other content is
  moved into a kept directory under the loop's state, keeping its relative
  path. The restore then goes on.
- **Each move is named** in the run log (one event per restore) and in the
  run's status line, with the path and where it went. The answer exits 1
  only when a move itself fails.
- **The metric** this change moves: answers refused at restore, counted
  from runs that park again with a `restore` reason and from overflow runs
  that die at the restore. Today 1 of the answers on 2026-11-15; target 0.
  (ADR 0015 is not on `server/main`, so no further form is taken.)

## Non-Goals

- Restoring a conflict of tracked files: `cherry-pick` conflicts still go
  to the answer's turn (`coding-loop/FR-382`).
- Deleting the kept directory. Its cleanup is the existing worktree
  reaper's schedule (`coding-loop/FR-006`), unchanged here.
- Explaining why the file was there.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-494` (a restore moves aside the leftovers
  it would overwrite).

## Impact

- lagrange_loop: `Lagrange.Loop.Worktree.restore/2` (the move), the two
  callers in `Lagrange.Loop.Runner`, `Lagrange.Loop.HostProfile` (the kept
  directory), `Lagrange.Loop.Status` (the status line).
