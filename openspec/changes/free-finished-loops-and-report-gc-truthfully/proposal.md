## Why

`mix lagrange.loop gc` keeps a loop whose recorded outcome is `waiting`
even after every run of it converged, and it prints `removed branch` for
a branch git refused to delete. So disk stays held and the output a
person reads is wrong. Evidence: the measurements below, recorded in
design.md, `## Evidence`.

MEASURED 2026-11-16, triage of the loop host (source:
`~/loops/logs/parked-triage-2026-11-16.tsv` on dev1), by the point numbers
of the triage:

- (5) gc keeps loops whose outcome is `waiting` although no run of theirs
  waits: 4 loops, about 8 GB. `Lagrange.Loop.Gc` keeps a loop by its
  outcome as well as by its task runs, where `coding-loop/FR-374` keys
  parked on the task runs alone.
- (7) gc printed `removed branch` for a branch checked out in a worktree
  that git did not delete: 12 cases. `Gc.apply/2` ignores each step's
  result and the command prints its plan.
- (6) 26 worktrees with no loop row, 128 commits not on the base, and (8)
  8 live systemd loops labelled interrupted by a stale owner pid: both are
  covered, see the table.

## What Changes

- **A loop is parked only by its runs** (`coding-loop/FR-510`). gc counts a
  loop as parked only while one of its task runs is `waiting` or
  `stalled`; a loop that recorded `waiting` or `stalled` and has none left
  is an ended loop. Before gc deletes an ended loop's branch that holds
  commits the base lacks, it writes the head to `refs/loop-attic/<branch>`
  and names the count.
- **gc reports what happened** (`coding-loop/FR-511`). It never offers a
  branch checked out in a worktree it keeps; it prints `removed` only for
  what is gone afterwards, names each failed step with git's reason, and
  exits non-zero when one failed.

### Already covered (cited, not re-specified)

| Point | Count | Covered by | State |
| --- | --- | --- | --- |
| (5) `waiting` outcome kept | 4 loops, about 8 GB | `coding-loop/FR-374` keys parked on task runs; the code also keys on the outcome | gap: FR-510 |
| (6) worktrees with no loop row | 26, 128 unpushed commits | `coding-loop/FR-352` lists worktrees from git (S1); `coding-loop/FR-353` ages out unmerged ones with the branch and an attic ref kept (S2) | covered (approved, 0 of 6 tasks) |
| (7) `removed branch` not removed | 12 | none | gap: FR-511 |
| (8) live unit read as interrupted | 8 loops | `coding-loop/FR-353` unit-based liveness (S1) | covered (approved, 0 of 6 tasks) |

Points (1) to (4) and (9) to (12) are the parked runs' and are in
`end-and-repair-parked-runs`.

## Non-Goals

- Listing worktrees from git, the worktree age rule and unit liveness:
  `keep-a-hosts-workspace-under-a-ceiling`.
- Withdrawing parked runs: `end-and-repair-parked-runs`.
- Deleting attic refs; `gc --attic` of `coding-loop/FR-353` lists them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-510` and `coding-loop/FR-511`.

## Impact

- `packages/lagrange_loop` (app `lagrange_loop`): `Lagrange.Loop.Gc`
  (`plan/3`'s sort, the branch filter, the attic write, `apply/2` returning
  each step's result) and `Mix.Tasks.Lagrange.Loop` (`gc` prints results,
  not the plan, and its exit code).
- No resource change.

## Metric

- Disk held by loops with no parked run: about 8 GB over 4 loops; target 0
  after one gc.
- gc lines that name a removal git did not make: 12; target 0.
