## Decisions

- D1 The rotational fact is `lsblk -ndo ROTA` of the root mount's source,
  the value of its `queue/rotational` in sysfs; a container or a source lsblk
  does not know reads as not rotational, so nothing is changed there.
- D2 The role hands the fact to the seats through the lane-gate settings
  (`LANE_GATE_IO_FULL`, `LANE_GATE_BUILD_TMPFS`), empty on another disk; the
  script reads no sysfs itself.
- D3 The seat IO bound is 30, not the heavy queue's 10 (`testing/FR-9330`):
  on 178 the turns and postgres alone keep `full avg60` above 10, so a bound
  of 10 would hold every lane gate. Lane prep stays at 35, above it, so a
  lane is not held at a pressure where its seats still run.
- D4 Landings and a main prove are not held on IO, as for the memory floor
  (`deployment/FR-9337`): few, and every lane waits on them.
- D5 The build directory is keyed ACCOUNT-REPO-SEAT and names its seat's
  lock in `.holder`; eviction skips a build whose lock names a live process,
  so no two seats share a directory and no running build is removed.
- D6 The `/tmp/gl-*` sweep is a root timer running `find`, hourly, not a
  script copy; the daily per-account sweep (`deployment/FR-357`) stays.

## Measurements

- MEASURED 2026-12-20 11:58 (178, before, hand settings of grant 20 already
  applied): IO pressure `full avg60` 56.91, `avg300` 48.19.
- MEASURED 2026-12-20 12:31 (178, same): `full avg60` 49.54, `avg300` 59.46;
  root mount `noatime,lazytime,commit=60`, `sda` rotational 1. Owner's
  reading of the same day: `full avg60` 25-65% for hours; jbd2 5.3 MB/s,
  seat beams 1.5 MB/s, postgres 0.16 MB/s.
- After: a later task, a day of 178 after the landing and a converge.

## Forward review

### Related changes

`mix gatehouse.openspec.related` could not compile here (deps owned by
another account); by name, `admit-every-start-through-one-measured-room`
(`testing/FR-9330`, the room's IO bound for turns, lanes and the heavy
queue) and `admit-a-lane-gate-run-by-measured-resources` (the seat claim's
memory and core rules) are extended, not superseded; `keep-lanes-from-filling-the-disk`
and `reclaim-the-loop-hosts-disk-below-its-floor` are about disk space, not
write pressure.

### Options

Two-way door: every setting is a role variable or a settings line; removing
the task file and the two settings lines puts the host back, and the tmpfs
holds only rebuildable builds.

### Load and time budget

A claim reads one more pressure file (microseconds). Placing a build runs
`du -sk` on the seat's tmpfs directory and `df` once per run, in memory. A
cold build after a reboot or an eviction costs one full compile of the seat.

### Complexity

Eviction is O(builds in the tmpfs), at most accounts x repositories x seats
(today 2 x 2 x 4).

### Resource bounds

The tmpfs is capped by its `size` (40% of RAM); a seat uses it only while its
last build plus the margin fits, and memory pressure still holds claims
(`deployment/FR-2638`). Nothing new runs between seat runs but the hourly
`find`.

### Recursion and re-entry

Two claims of one account place builds under their own seat locks; a claim
never removes a build whose seat lock is live, its own excluded.

### Failure and degraded mode

No tmpfs mounted, no room, or a gone directory: the seat builds on disk or
cold, and the gate runs. A missing pressure file holds nothing.

### Security and tenancy

The tmpfs is mode 1777 like `/tmp`; each account removes only directories it
owns. No secret is read or written.

### Public interface

New settings lines `LANE_GATE_IO_FULL`, `LANE_GATE_BUILD_TMPFS`,
`LANE_GATE_BUILD_MARGIN_MB`; new role variables in `defaults/main.yml`
(`lagrange_io_*`, `lagrange_lane_build_*`, `lagrange_lane_gate_io_full`,
`lagrange_gl_sweep_*`). Unset settings keep the old behaviour.

### Observability

A seat's first lines say `builds in DIR`, `builds on disk: ...` or `removes
the build NAME`; a held claim says `io pressure P at or over the bound B
(full avg60)`. The record `lane-gate-REPO-SEAT.build-kb` holds each build's
size. IO pressure `full avg60` on the health pass is the number to watch.

### Second and third step

With seats in memory the next writer is the agents' worktrees; a lane's
`_build` could move the same way.

### Grounding

`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`,
`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/disk_io.yml`,
`packages/gatehouse/lib/gatehouse/heavy_run/room.ex`.
