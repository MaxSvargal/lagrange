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
  in `/etc/sysctl.d/60-lagrange-io.conf`, `core.fsync=committed` in each
  mirror, and zswap ahead of the swap file on the same disk (178 swapped out
  5.6 MB/s on 2026-12-24). On any disk a root timer removes the lane-gate run directories
  `/tmp/gl-*` once 12 hours unchanged.
- `deployment/FR-9361`: the base tree a gate step compares with is exported
  once per base commit and account, with no archive file (178 on 2026-12-24:
  a 97 MB tar per run, the same commit exported twice within a minute, 89
  left in `/tmp`), and a test run removes its configuration folder (1955 left).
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
lane-gate settings template, `files/lagrange-lane-gate`) in
`packages/gatehouse` `Gatehouse.Bookkeeping.AtBase` and a test of
`Gatehouse.HeavyRun.Room` (unchanged code), and in
`packages/lagrange_test_kit` (`lagrange_test_kit`) the run's configuration folder. No
dependency on an open change.
