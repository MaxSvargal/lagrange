## ADDED Requirements

### Requirement: `deployment/FR-1690` - a lane-gate run cannot signal every process of the account

The `loop_host` role SHALL install `lagrange-killshield` beside `lagrange-lane-gate`. The shield SHALL run its command under a seccomp filter, inherited by every descendant, that answers `kill(-1, SIG)` with EPERM and passes every other `kill`; `lagrange-killshield --check` SHALL exit 0 only when the filter refuses `kill(-1, 0)` in a child. The lane-gate entry SHALL start the run unit's command under the shield (`LANE_GATE_SHIELD`, else the shield beside the entry) when its check exits 0, and otherwise SHALL start it without the shield and print `lane-gate: the run has no kill shield: PATH fails its check`.

#### Scenario: the shield refuses kill(-1) {#deployment/FR-1690/S1}
- **GIVEN** the role's `lagrange-killshield`
- **WHEN** it runs `sh -c 'kill -0 -1; kill -0 $$'`, and `--check`
- **THEN** the first kill fails, the kill of the shell's own pid succeeds, the same script without the shield still signals its own pid (in a run that is not shielded already, it also succeeds on kill(-1, 0)), and `--check` exits 0

#### Scenario: the run's command starts under the shield {#deployment/FR-1690/S2}
- **GIVEN** a lane-gate seat whose shield passes its check, then one whose shield fails it
- **WHEN** a lane's gate runs on each
- **THEN** the unit's command is the shield running `LANE_GATE_AS` on the first, `LANE_GATE_AS` itself on the second with the line naming the failed shield, and without `LANE_GATE_SHIELD` the shield beside the entry is used

### Requirement: `deployment/FR-1691` - the lane gate counts the account's units ended by SIGKILL

`lagrange-lane-gate REPO killed` SHALL be read only and SHALL print, from the account's user journal of the last `LANE_GATE_KILLED_S` seconds (3600 when unset), one line `killed EPOCH COUNT` per second in which COUNT units ended with `code=killed, status=9/KILL`, oldest first. A unit that ended by another signal or by an exit status SHALL not count.

#### Scenario: seconds with their counts {#deployment/FR-1691/S1}
- **GIVEN** a journal with three units killed by signal 9 in one second, one in another, one ended by signal 15 and one with exit status 137
- **WHEN** `lagrange-lane-gate demo killed` runs
- **THEN** it prints `killed E1 1` and `killed E2 3`, and asks the user journal of the last 3600 s

### Requirement: `deployment/FR-1692` - a SIGKILL burst on the check host is an alert

The loop host's units collector SHALL, with a check host configured, write the `killed` lines of `lagrange-lane-gate REPO killed` for the first repository into `killed-host.txt`, and SHALL remove the file when the check host does not answer. The health pass SHALL find `killall:178` when a line of `killed-host.txt` counts more than `killall_units` (10) units, naming the largest count, its second in UTC and the number of such seconds; each finding SHALL be an alert item of `coding-loop/FR-1617`.

#### Scenario: a burst of 40 is an alert, 10 is not {#deployment/FR-1692/S1}
- **GIVEN** `killed-host.txt` with seconds of 3, 40 and 12 units
- **WHEN** the health pass runs, then again with seconds of 10 and 1
- **THEN** it finds `killall:178` naming 40 units, `2026-11-29T23:41:42Z` and 2 such seconds, then none

#### Scenario: the collector asks the check host once {#deployment/FR-1692/S2}
- **GIVEN** a check host with two repositories that answers `killed` with two lines and one other line
- **WHEN** the collector runs, then again while the check host does not answer
- **THEN** `killed-host.txt` holds the two lines and the check host was asked once, then the file is gone
