## ADDED Requirements

### Requirement: `deployment/FR-575` - a lane-gate entry ends within its wall time plus the grace, with a verdict

A lane-gate entry whose run reaches its wall time SHALL first append `lane-gate: seat N of REPO ran over its wall time of S s; stopped` to the run log and write exit 124 to the seat's lock, then stop the run's unit, and SHALL exit 124 no later than `LANE_GATE_GRACE_S` after the wall time. A HUP, INT or TERM that the entry receives while it ends SHALL NOT end it before its verdict, its exit, its copier and watchdog, its unit and its lock are done. When the unit's stop has not finished after half the grace, the entry SHALL kill the unit. Once the entry has exited, no process it started SHALL remain, and the client's standard output SHALL have reached end of file.

#### Scenario: a holder terminated at its wall time still ends with its verdict {#deployment/FR-575/S1}
- **GIVEN** a precommit entry with a wall time of 2 s and a grace of 6 s, a client reading its output, and a unit whose stop takes 3 s
- **WHEN** the run reaches its wall time and the entry is sent SIGTERM while it stops the unit, as a stale claim does
- **THEN** the client's output ends with the wall time line and reaches end of file within the wall time plus the grace, the client gets exit 124, no process of the entry or its unit remains, and the seat's lock is gone

#### Scenario: a unit that does not stop is killed within the grace {#deployment/FR-575/S2}
- **GIVEN** a precommit entry with a wall time of 2 s and a grace of 6 s, whose unit's stop never finishes
- **WHEN** the run reaches its wall time
- **THEN** the unit is killed with SIGKILL after half the grace, the run log and the client end with the wall time line, the entry exits 124 within the wall time plus the grace, and no process of the entry remains

### Requirement: `deployment/FR-576` - a stale claim and the copier judge by the run's own clocks

A lane-gate run SHALL write its deadline to its seat's lock, and a claim SHALL find a live holder stale by its wall time only when the wall time plus the grace has passed since that deadline. A lock with no deadline SHALL be judged from its start, as before. The copier SHALL count its client gone only when a write to the client fails, not when reading a log that grew while it was copied fails.

#### Scenario: a holder inside its own grace is not freed {#deployment/FR-576/S1}
- **GIVEN** a seat held by a live entry whose lock started 10 s before its deadline, with a wall time of 2 s and a grace of 6 s
- **WHEN** a claim of another bundle runs 7 s after the deadline
- **THEN** the claim exits 75 naming the holder and signals nothing

#### Scenario: a log that grows while it is copied reaches the client whole {#deployment/FR-576/S2}
- **GIVEN** a precommit whose gate prints 20,000 numbered lines without pause and a client reading its output
- **WHEN** the run ends green
- **THEN** the client got every numbered line in order and exit 0, and no gone mark was written
