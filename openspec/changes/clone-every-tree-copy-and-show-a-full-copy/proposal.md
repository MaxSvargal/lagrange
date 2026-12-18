## Why

Owner, 2026-12-19 (translated): "Let's optimize further", about the disk IO of loop host 178. The root file system
of 178 is ext4 (`findmnt /`), so every warm-build copy falls back silently to a byte copy: 178 shows full IO
pressure at 18-21%, 5.7 G of 8 G swap and 88% disk used (`df -h /`: 109 G free of 886 G). The loop volume
(`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/loop_volume.yml`) exists but is off by default
(`packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:489`) and is not on 178. Three copy sites
(`packages/gatehouse/lib/gatehouse/commit_gate.ex:336`, `packages/lagrange_loop/lib/lagrange/loop/task_gate.ex:117`,
`packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex:275`) try GNU `cp -c` first, which is
`--preserve=context`, not a clone. Nothing tells a person that the copies are full copies.

## Evidence

MEASURED 2026-12-18 on 178, ext4, IO pressure as above: one `gatehouse.lane.new` copy
(`cp -p -R -H --reflink=auto`) of a lane's `_build` (479 M) took 100.3 s and wrote 467.7 MB (913,496 blocks of
512 B, `/usr/bin/time %O`); its `deps` (119 M) took 69.6 s and wrote 118.1 MB. Together 169.9 s and 585.8 MB for one
lane.

## What Changes

- **`coding-loop/FR-10237`: every tree copy asks for a clone first through `Gatehouse.Clone.copy/3`.** It replaces
  the flag lists in `lane_new.ex`, `handback.ex`, `commit_gate.ex`, `task_gate.ex` and `tests/repeat.ex`.
- **`coding-loop/FR-10238`: `mix lagrange.loop doctor` warns "copies are full copies on FSTYPE"** from one probe of
  the loop root, cached per root; it refuses nothing.
- **`deployment/FR-9354`: `lagrange_loop_volume: auto` by default**, on where the loop root's probe fails.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: coding-loop/FR-10237, coding-loop/FR-10238 (added).
- `deployment`: deployment/FR-9354 (added).

## Non-Goals

- `lagrange.upgrade` (gatehouse is an optional dependency of `lagrange_gen`) and the hosting publish copy (it runs
  on the gateway through its backend; the gateway's tenants image is XFS already) keep their own flags.
- The volume's size rule and move rules stay as `loop_volume.yml` has them.

## Migration

Converge `--check` first: `lagrange-loop-volume plan` lists each piece it would move. A piece moves only while no
process holds it, so `worktrees` and busy slot pools stay on ext4 (`left:`) until idle; new pieces land on the volume
once `_loop` itself is mounted from it. Set `lagrange_loop_volume_gb` on 178 so that ext4 keeps 60 G free.

## Consumers

- `packages/lagrange_host/priv/ansible/roles/loop_host`: every loop host (178, 217) at its next converge after the pin bump. Cost: one converge and the idle window each piece needs to move.
  Escape hatch: `lagrange_loop_volume: false`.
- Products: none change code; their lanes, gates and loop slots copy through the helper.

## Metric

- `lane_new_copy_bytes`: 585.8 MB a lane on ext4 now; target near 0 (metadata only) on the volume.

## Impact

- gatehouse: `lib/gatehouse/clone.ex` (new), `commit_gate.ex`, `handback.ex`, `tests/repeat.ex`.
- gatehouse_openspec: `lane_new.ex`. lagrange_loop: `task_gate.ex`, `preflight.ex`, `mix lagrange.loop doctor`.
- lagrange_host: the loop_host role (`loop_volume.yml`, `main.yml`, `defaults/main.yml`, `files/lagrange-loop-volume`).
- Supersedes task 1.1 of `put-the-lane-gate-trees-on-the-reflink-volume` (one OS-keyed flag choice).
