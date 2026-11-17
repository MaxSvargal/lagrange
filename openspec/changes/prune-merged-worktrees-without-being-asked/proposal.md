## Why

Every day the lane worktrees fill the disk. On 2026-11-17 the Mac seat
had 45 GiB free of 926 GiB, and `mix gatehouse.lanes.prune`
(`testing/FR-1060`) would have freed 142 GiB across 85 worktrees whose
work the base already holds. The command is safe and correct, but
nothing runs it, so a person has to remember, and no one does until the
disk is full and a gate refuses with `environment: disk`. The prune
is `packages/gatehouse/lib/mix/tasks/gatehouse.lanes.prune.ex`, the floor
is `packages/gatehouse/lib/gatehouse/disk.ex`. The design's `## Evidence` holds the numbers.

## What Changes

- A landing prunes the worktrees of the branches it landed, on the seat
  that holds them (`testing/FR-1340`).
- `mix gatehouse.lane.new` prunes first when the free disk is below the
  prepush floor of `Gatehouse.Disk`. A seat that holds worktrees of
  branches landed elsewhere sheds them on its next `lane.new`
  (`testing/FR-1341`).
- `mix gatehouse.seat.install` registers the repository on the seat and
  installs, idempotently, a daily macOS LaunchAgent. The agent runs
  `mix gatehouse.seat.prune`, which runs `mix gatehouse.lanes.prune` in
  each registered repository and logs to one file
  (`testing/FR-1342`). No plist is written by hand.
- All three paths use the one verdict of `Gatehouse.Worktrees.plan/1`,
  so none of them ever removes an unclean, unmerged, locked or current
  worktree (`testing/FR-1060`, unchanged).

## Non-Goals

- Changing what counts as finished (`testing/FR-1060`) or the disk
  floors (`testing/FR-1057`).
- Removing `_build` or `deps` of kept worktrees, or shrinking the main
  checkout.
- A systemd timer for Linux seats. They prune on landing and on
  `lane.new`; a timer is a later change if that proves too slow.
- Deleting lanes on a seat the landing did not run on from the landing
  itself (no ssh from a landing).

## Capabilities

### New Capabilities

### Modified Capabilities
- `testing`: `FR-1340`, `FR-1341`, `FR-1342` are new. They build on
  `FR-1060` (what is finished) and `FR-1057` (the disk floor).

## Impact

- `packages/gatehouse`: new `Gatehouse.Worktrees.Prune` (the body of
  `mix gatehouse.lanes.prune`, now callable), new
  `mix gatehouse.seat.install` and `mix gatehouse.seat.prune`, a new
  `Gatehouse.Seat` module for the registry and the plist.
- `packages/gatehouse_openspec`: `Gatehouse.OpenSpec.Land` and
  `Gatehouse.OpenSpec.LaneNew` call the prune.
- `docs/agents/` seat setup note: one line naming the install task.
- No new dependency. No change to approved specs or contracts.

Assumption: the daily run at 04:00 local time is early enough. The
agent logs to `~/Library/Logs/lagrange/seat-prune.log`.
