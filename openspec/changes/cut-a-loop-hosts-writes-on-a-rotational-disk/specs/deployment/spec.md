## ADDED Requirements

### Requirement: `deployment/FR-9360` - a loop host on a rotational disk keeps its write settings

The `loop_host` role SHALL read whether the root mount's disk is rotational
(`lsblk -ndo ROTA`, its `queue/rotational`). Only then SHALL it keep the
root mount's fstab options with `noatime`, `lazytime` and `commit=60` in
place of any atime, lazytime or commit option, the writeback settings
`vm.dirty_expire_centisecs=12000`, `vm.dirty_writeback_centisecs=1500`,
`vm.dirty_ratio=40` and `vm.dirty_background_ratio=10` in
`/etc/sysctl.d/60-lagrange-io.conf`, and `core.fsync=committed` in each
mirror's config, applying a changed mount or sysctl file at once; a second
converge SHALL change nothing. On any disk a root timer SHALL remove each
`gl-*` directory at the top of `/tmp` unchanged for 720 minutes, hourly.

#### Scenario: a rotational root disk takes the settings once {#deployment/FR-9360/S1}
- **GIVEN** a root disk whose `queue/rotational` is 1 and an fstab root line with `errors=remount-ro,relatime`
- **WHEN** the role converges twice
- **THEN** the root line holds `errors=remount-ro,noatime,lazytime,commit=60`, the sysctl file the four settings, each mirror `core.fsync=committed`, the root is remounted and the sysctl file loaded once, and the second converge changes nothing

#### Scenario: another disk takes none of them {#deployment/FR-9360/S2}
- **GIVEN** a root disk whose `queue/rotational` is 0
- **WHEN** the role converges
- **THEN** the fstab, the sysctl directory and the mirrors are untouched, and the sweep timer is enabled

#### Scenario: the sweep removes a run directory left 12 hours {#deployment/FR-9360/S3}
- **GIVEN** `/tmp/gl-old` 13 hours old, `/tmp/gl-new` new and `/tmp/loop-base-old` 13 hours old
- **WHEN** the sweep's service runs
- **THEN** `gl-old` is gone and the other two stay

### Requirement: `deployment/FR-9361` - a lane-gate seat builds in memory on a rotational disk

On a rotational root disk the role SHALL mount a tmpfs at `/srv/lane-build`
of `size=40%` by default, in the fstab, and name it to the lane-gate seats.
A seat run SHALL then make its clone's `_build` and each `packages/*/_build`
of a Mix package links into its own directory ACCOUNT-REPO-SEAT there, the
directory naming its seat's lock, while the tmpfs's free space and that
directory's size hold the seat's last measured build plus
`LANE_GATE_BUILD_MARGIN_MB` (2048); short of that it SHALL first remove the
least recently placed directory of its account whose seat lock names no
live process. Still short, or with no tmpfs there, the builds SHALL be
directories on disk. A link whose directory is gone SHALL get a new empty
one, a cold build, never a failed gate. Each run SHALL record its build's
size.

#### Scenario: a seat builds in its own tmpfs directory {#deployment/FR-9361/S1}
- **GIVEN** a rotational host's settings and a tree with `packages/p/mix.exs`
- **WHEN** a lane run takes seat 1, and runs again after its directory is gone
- **THEN** `_build` and `packages/p/_build` link into `ACCOUNT-demo-1`, the size is recorded, and the second run passes with the directory made again

#### Scenario: no room for the last build {#deployment/FR-9361/S2}
- **GIVEN** a recorded last build larger than the tmpfs
- **WHEN** a lane run takes the seat
- **THEN** it says `builds on disk:`, `_build` is no link and the seat's tmpfs directory is gone

#### Scenario: the least recently placed idle build goes first {#deployment/FR-9361/S3}
- **GIVEN** a full tmpfs holding another seat's build whose lock is gone, then one whose lock names a live process
- **WHEN** a lane run takes seat 1
- **THEN** the idle build is removed and the seat builds in memory; the held build stays and the seat builds on disk

### Requirement: `deployment/FR-9362` - a lane seat claim waits on IO pressure on a rotational disk

On a rotational root disk the role SHALL set `LANE_GATE_IO_FULL` (30). A
lane claim of `lagrange-lane-gate` SHALL then be refused with `io pressure P
at or over the bound B (full avg60); the host is busy` and exit 75 while
`/proc/pressure/io` `full avg60` is at or over it, and a heavy claim with
`--wait` SHALL wait it out in the heavy queue. A landing, a main prove and
a running seat SHALL not be held or touched, and with no bound nothing
changes. Lane prep (`Gatehouse.HeavyRun.Room`, kind `lane`) SHALL go on at
the seats' bound and wait at its own, 35; a turn SHALL not wait on IO.

#### Scenario: IO pressure at the bound refuses a lane claim {#deployment/FR-9362/S1}
- **GIVEN** a rotational host's settings and IO pressure `full avg60` 44.03, then 29.50
- **WHEN** a lane run claims a seat
- **THEN** the first exits 75 with `io pressure 44.03 at or over the bound 30 (full avg60); the host is busy` and starts nothing, and the second runs

#### Scenario: no bound, or a landing, is not held {#deployment/FR-9362/S2}
- **GIVEN** IO pressure `full avg60` 44.03
- **WHEN** a landing claims a seat, and a lane claims one with `LANE_GATE_IO_FULL` empty
- **THEN** both run

#### Scenario: lane prep goes on at the seats' bound {#deployment/FR-9362/S3}
- **GIVEN** IO pressure `full avg60` 30.0, 34.99, then 35.0
- **WHEN** `Gatehouse.HeavyRun.Room.held/3` is asked for a lane, and for a turn at 65.0
- **THEN** the lane is held only at 35.0 and the turn never
