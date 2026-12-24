## Decisions

- D1 The rotational fact is `lsblk -ndo ROTA` of the root mount's source,
  the value of its `queue/rotational` in sysfs; a container or a source lsblk
  does not know reads as not rotational, so nothing is changed there.
- D2 The role hands the fact to the seats through the lane-gate settings
  (`LANE_GATE_IO_FULL`), empty on another disk; the
  script reads no sysfs itself.
- D3 The seat IO bound is 30, not the heavy queue's 10 (`testing/FR-9330`):
  on 178 the turns and postgres alone keep `full avg60` above 10, so a bound
  of 10 would hold every lane gate. Lane prep stays at 35, above it, so a
  lane is not held at a pressure where its seats still run.
- D4 Landings and a main prove are not held on IO, as for the memory floor
  (`deployment/FR-9337`): few, and every lane waits on them.
- D5 Builds stay on disk. A tmpfs for them (the first draft of FR-9361) is
  charged to the group of the run that writes it, and on 2026-12-24 that
  group, not the disk, was the first limit: 47.5 GB of 49.4 with swap-out and
  14.3 MB/s of page-cache refaults, which are disk IO of their own.
- D6 The `/tmp/gl-*` sweep is a root timer running `find`, hourly, not a
  script copy; the daily per-account sweep (`deployment/FR-357`) stays.
- D7 The base export is named by the account and the git tree id of the fork,
  not its commit id: `Gatehouse.Base.fork/2` makes a merge commit of its own
  on each run when the base and its upstream diverge, so one base has many
  commit ids and one tree id. The checkout's path is not in the name.
- D8 The snapshot of a clean worktree is HEAD's tree, read with no copy of
  the index (`Lagrange.Loop.Worktree.snapshot_tree/1`).

## Measurements

- MEASURED 2026-12-20 11:58 (178, before, hand settings of grant 20 already
  applied): IO pressure `full avg60` 56.91, `avg300` 48.19.
- MEASURED 2026-12-20 12:31 (178, same): `full avg60` 49.54, `avg300` 59.46;
  root mount `noatime,lazytime,commit=60`, `sda` rotational 1. Owner's
  reading of the same day: `full avg60` 25-65% for hours; jbd2 5.3 MB/s,
  seat beams 1.5 MB/s, postgres 0.16 MB/s.
- MEASURED 2026-12-24 10:37-10:41 (178): disk busy 100%, read 29 MB/s, write
  19 MB/s; swap-out 5.6 MB/s, page-cache refaults 14.3 MB/s; one seat's base
  export 4.15 MB/s of the 7 MB/s its account wrote.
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
the task file and the settings line puts the host back.

### Load and time budget

A claim reads one more pressure file (microseconds). The first run at a new
base commit exports it, the others wait for that export and reuse it.

### Complexity

One base tree per commit and account; the older ones go with the daily sweep.

### Resource bounds

zswap takes at most its pool share of RAM (20%) and holds pages that would
otherwise be written to the swap file. Nothing new runs between seat runs
but the hourly `find`.

### Recursion and re-entry

Two runs that ask for one base at once: the first exports, the other takes
its tree; a killed export leaves a staging folder nobody reads.

### Failure and degraded mode

A failed export compares with no base, as today. A kernel without zswap
keeps the plain swap file. A missing pressure file holds nothing.

### Security and tenancy

The base tree is readable by its account only. No secret is read or written.

### Public interface

New settings line `LANE_GATE_IO_FULL`; new role variables in
`defaults/main.yml` (`lagrange_io_*`, `lagrange_lane_gate_io_full`,
`lagrange_gl_sweep_*`). Unset settings keep the old behaviour.

### Observability

A held claim says `io pressure P at or over the bound B (full avg60)`. IO
pressure `full avg60` on the health pass is the number to watch.

### Second and third step

The next writers are the seats' and the agents' builds, which stay on disk
(D5), and git's own files. The IO weights of the units need the `io`
controller delegated to user units, which 178 does not do.

### Grounding

`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`,
`packages/lagrange_host/priv/ansible/roles/loop_host/tasks/disk_io.yml`,
`packages/gatehouse/lib/gatehouse/heavy_run/room.ex`.
