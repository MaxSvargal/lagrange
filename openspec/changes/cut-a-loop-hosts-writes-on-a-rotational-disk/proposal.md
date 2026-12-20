## Why

The loop host 178 (64 vCPU, 62 GB RAM, one virtual rotational disk `sda`,
ext4) ran at IO pressure `full avg60` 25-65% for hours on 2026-12-20. The
writers were jbd2 at about 5.3 MB/s, the lane-gate seats' builds and tests
at about 1.5 MB/s and postgres at 0.16 MB/s: small random metadata writes
saturate the disk. Agent turns no longer wait on IO (hotfix `eb3c76d89a`),
but seat runs are admitted on cores and memory only (`host_busy` in
`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1850`;
the IO bound of `packages/gatehouse/lib/gatehouse/heavy_run/room.ex:26` holds
lane prep and the heavy queue, not a seat claim) and keep writing. The
owner applied four host settings by hand (grant 20) that a converge would
not keep.

## What Changes

- `deployment/FR-9360`: role `loop_host` reads whether the root disk is
  rotational and, only then, keeps the root mount at
  `noatime,lazytime,commit=60` in the fstab and now, the writeback settings
  in `/etc/sysctl.d/60-lagrange-io.conf`, and `core.fsync=committed` in each
  mirror. On any disk a root timer removes the lane-gate run directories
  `/tmp/gl-*` once 12 hours unchanged.
- `deployment/FR-9361`: on a rotational root disk the role mounts a tmpfs at
  `/srv/lane-build` (40% of RAM by default, in the fstab so a reboot mounts
  it again) and `lagrange-lane-gate` puts a seat's `_build` and each
  `packages/*/_build` there while it has room for the seat's last measured
  build plus a margin, removing the least recently placed build no live seat
  holds first; else the build stays on disk. A gone directory is a cold
  build, never a failed gate.
- `deployment/FR-9362`: on a rotational root disk a lane seat claim waits
  while IO pressure `full avg60` is at or over 30; landings, main proves and
  running seats are untouched, turns stay exempt. Lane prep keeps its own
  bound of 35 (hotfix `7d5e70f3ede`), above the seats'.

## Capabilities

### New Capabilities

### Modified Capabilities
- `deployment`: three requirements for a loop host on a rotational disk.

## Impact

`packages/lagrange_host` (role `loop_host`: `tasks/disk_io.yml`, the
lane-gate settings template, `files/lagrange-lane-gate`) and a test in
`packages/gatehouse` (`Gatehouse.HeavyRun.Room`, unchanged code). No
dependency on an open change.
