---
status: draft
---

## Why

Owner, 2026-12-07 (translated): "Yes, take them all. Some already have specs; update them and take them into work."
This answers the orchestrator's 11 proposals to bring precommit on loop host 217 to 5 to 10 minutes by performance
work, not by limiting loops. This is the one about copies: each gate snapshot copies `deps` and `_build` byte by
byte.

The copy that runs byte by byte is `packages/lagrange_loop/lib/lagrange/loop/task_gate.ex:117`; the measured facts are under `## Evidence`.

## Evidence

Measured read-only on loop@217.194.148.240, 2026-12-07:

- `/` is ext4 on `/dev/vda1`, 93% used (22.9 G free of 295 G). An XFS volume `loop-reflink` (`loop1`) exists and is
  mounted at `/var/lib/lagrange-loop/loop-volume`, bind-mounted at `~/loops/_loop/{gates,accounts,patches,patches-trim,
  sessions,turns}` and at the slots `axonn-98371187` and `reelsberry-17edaea5`. So the role
  (`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/loop_volume.yml`, `lagrange_loop_volume`, default false
  at `packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:413`) has moved part of the loop root.
- The slot `lagrange-791e6889` is not among those mounts: its `.gate-1` tree is on ext4 and holds `deps` 136 M and
  `_build` 829 M, copied for each snapshot. `~/loops/_loop/slots/*/.gate-*` count: 6 over 6 slots.
- `/home/loop/lane-gate` (`lagrange_loop_lane_gate_dir: "~/lane-gate"`, `packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:199`), the seats' clones
  that every lane gate and prepush runs in, holds 26 G on ext4: it is outside `~/loops/_loop`, so the volume never
  reaches it.
- The copy order is wrong on Linux. `Lagrange.Loop.TaskGate.clone/2` (`packages/lagrange_loop/lib/lagrange/loop/task_gate.ex:117`)
  and `Gatehouse.CommitGate.clone_build/2` (`packages/gatehouse/lib/gatehouse/commit_gate.ex:310`) try `cp -c -p -R`
  first; GNU `cp -c` is `--preserve=context`, it succeeds and copies bytes, so their `--reflink=auto` entry is never
  reached (`packages/gatehouse/CHANGELOG.md:5` records the same flag as a Linux trap).
  `Gatehouse.Handback.clone/2` (`packages/gatehouse/lib/gatehouse/handback.ex:429`) already picks by OS.
  `lagrange-trainq` copies with `cp -a` (`files/lagrange-trainq:965,976,994`), which clones only on coreutils 9.

### Open changes matched

- `seed-a-new-worktree-from-the-main-checkout` (cloning a new worktree on APFS and reflink file systems): a different
  object, the session start; cited, not edited.
- `share-one-read-only-dependency-build-across-slots`, `seed-a-release-slot-with-its-own-build`,
  `budget-each-loops-machine-share`, `sweep-idle-slots-and-workspaces`: mention reflink or slot disk; none moves the
  seats or fixes the copy flags. Cited, not edited.
- No draft matched `reflink`; the volume role itself (`68a3aa9c0e`, `cae9fe4a53`) is landed code, this change covers
  its gaps.

## What Changes

- **`coding-loop/FR-2066`: a tree copy on Linux asks for a reflink first.** The flags go by the OS as in
  `Handback.clone/2`: macOS `-c -p -R`, elsewhere `--reflink=auto -p -R`, then `-p -R`, in `TaskGate`, `CommitGate`,
  `Tests.Repeat` and the trainq's `cp -a` lines. On a file system without reflink the copy stays a plain copy, as now.
- **`deployment/FR-2047`: the lane-gate seats live on the loop volume.** With `lagrange_loop_volume` on, the converge
  places `lagrange_loop_lane_gate_dir` on the volume the way it places a slot, so a seat's clone and the gate trees
  beside the slots share one reflink file system.
- **`deployment/FR-2048`: a piece the volume could not move is named until it moves.** The health pass alerts on each
  `left:` piece with the process that holds it, instead of the converge's debug line, and the next converge retries.

## Migration of an existing host

No piece is copied twice or lost: `lagrange-loop-volume move` moves a piece only while no process uses it, bind-mounts
it back at its path and leaves any other piece in place (`files/lagrange-loop-volume:5`). A host moves in three
converges: set `lagrange_loop_volume: true`; converge with the loops of that slot idle (the pieces `left:` are listed
by the alert); the converge repeats until none is left. The lane-gate dir moves the same way, one seat at a time while
its lock is free. A rollback is `umount` of the bind plus the files the volume holds copied back, in the role's
reverse task.

## Non-Goals

- Changing the volume's size rule or its filesystem (`xfs`, `reflink=1`).
- Reflink for a host that has no volume: its copies stay plain.

## Capabilities

### Modified Capabilities

- `deployment`: `deployment/FR-2047`, `deployment/FR-2048` (added).
- `coding-loop`: `coding-loop/FR-2066` (added).

## Consumers

- `packages/lagrange_host/priv/ansible/roles/loop_host`: every loop host (217, 178), at the converge after the pin bump.
  Cost: one converge per host plus the idle window the
  move needs.
  Escape hatch: `lagrange_loop_volume: false` leaves the tree as it is.
- Products: none; their gates run on the host.

## Impact

- lagrange_loop: `lib/lagrange/loop/task_gate.ex`. gatehouse: `lib/gatehouse/commit_gate.ex`, `lib/gatehouse/tests/repeat.ex`.
- lagrange_host: the loop_host role (`loop_volume.yml`, `lane_gate.yml`, `files/lagrange-trainq`, `defaults/main.yml`, the health pass).
