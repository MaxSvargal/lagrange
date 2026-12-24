## ADDED Requirements

### Requirement: `deployment/FR-9360` - a loop host on a rotational disk keeps its write settings

The `loop_host` role SHALL read whether the root mount's disk is rotational
(`lsblk -ndo ROTA`, its `queue/rotational`). Only then SHALL it keep the
root mount's fstab options with `noatime`, `lazytime` and `commit=60` in
place of any atime, lazytime or commit option, the writeback settings
`vm.dirty_expire_centisecs=12000`, `vm.dirty_writeback_centisecs=1500`,
`vm.dirty_ratio=40` and `vm.dirty_background_ratio=10` in
`/etc/sysctl.d/60-lagrange-io.conf`, and `core.fsync=committed` in each
mirror's config, and compressed swap in memory (zswap, the compressor and
pool share of role `confinement`) ahead of its swap file, applying a changed mount or sysctl file at once; a second
converge SHALL change nothing. On any disk a root timer SHALL remove each
`gl-*` directory at the top of `/tmp` unchanged for 720 minutes, hourly.

#### Scenario: a rotational root disk takes the settings once {#deployment/FR-9360/S1}
- **GIVEN** a root disk whose `queue/rotational` is 1 and an fstab root line with `errors=remount-ro,relatime`
- **WHEN** the role converges twice
- **THEN** the root line holds `errors=remount-ro,noatime,lazytime,commit=60`, the sysctl file the four settings, each mirror `core.fsync=committed`, zswap is on, the root is remounted and the sysctl file loaded once, and the second converge changes nothing

#### Scenario: another disk takes none of them {#deployment/FR-9360/S2}
- **GIVEN** a root disk whose `queue/rotational` is 0
- **WHEN** the role converges
- **THEN** the fstab, the sysctl directory and the mirrors are untouched, and the sweep timer is enabled

#### Scenario: the sweep removes a run directory left 12 hours {#deployment/FR-9360/S3}
- **GIVEN** `/tmp/gl-old` 13 hours old, `/tmp/gl-new` new and `/tmp/loop-base-old` 13 hours old
- **WHEN** the sweep's service runs
- **THEN** `gl-old` is gone and the other two stay

### Requirement: `deployment/FR-9361` - a gate run writes no copy twice and leaves none behind

A step that reads the base tree of a checkout SHALL export it at most once
per base commit and account on a host, whichever seat, worktree or run asks,
SHALL write no archive file beside the extracted tree, and SHALL reuse a
tree another run is exporting instead of exporting it again. A test run
SHALL remove the configuration folder it made for itself when its VM ends,
and the daily scratch sweep (`deployment/FR-357`) SHALL remove one a killed
run left.

#### Scenario: two checkouts at one base export it once {#deployment/FR-9361/S1}
- **GIVEN** two worktrees of one repository whose HEADs left the base at the same commit
- **WHEN** both ask for the base tree at once, and one asks again
- **THEN** all three answers name one directory, git exported the commit once, and no `.tar` file is left

#### Scenario: a test run leaves no configuration folder {#deployment/FR-9361/S2}
- **GIVEN** a test run that made its `lagrange-test-config-*` folder
- **WHEN** its VM ends
- **THEN** the folder is gone, and the sweep removes a day-old one of a killed run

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
