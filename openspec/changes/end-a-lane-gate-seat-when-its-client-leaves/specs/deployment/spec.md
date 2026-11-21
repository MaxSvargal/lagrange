## ADDED Requirements

### Requirement: `deployment/FR-433` - a lane-gate seat ends its run when the client leaves

While a lane-gate run holds a seat, the entry script SHALL check at least
every 15 seconds that the ssh session that started it is alive (its
session's `sshd` process exists) and that the script still has its
original parent process. When either is gone, it SHALL stop the run's unit, restore the
clone, free the seat within 60 seconds of the client leaving, and append
an `orphaned` line naming the tree to the seat log.

#### Scenario: the client is killed without a hangup {#deployment/FR-433/S1}
- **GIVEN** a lane-gate run whose gate sleeps for 10 minutes, started under a stub session process
- **WHEN** the stub session process is killed with `SIGKILL`
- **THEN** within 60 seconds the unit is stopped, the seat's lock is gone and the seat log holds one `orphaned` line naming the tree

### Requirement: `deployment/FR-434` - a lane-gate run has a hard time limit from its measured durations

The entry script SHALL start the run's unit with `RuntimeMaxSec` set to
the larger of `LANE_GATE_LIMIT_FLOOR` (default 20 minutes) and
`LANE_GATE_LIMIT_FACTOR` (default 3) times the p90 of the last 20
durations of that repository and gate in the seat's duration log, or
`LANE_GATE_LIMIT_DEFAULT` (default 90 minutes) with fewer than 5. It SHALL
append each finished run's duration to that log. A run stopped by the
limit SHALL exit 124 with a line naming the limit, and its seat SHALL be
freed.

#### Scenario: the limit follows the measured p90 {#deployment/FR-434/S1}
- **GIVEN** a duration log with 20 precommit rows whose p90 is 600 seconds
- **WHEN** a precommit run starts
- **THEN** its unit is started with `RuntimeMaxSec=1800`

#### Scenario: a run past its limit ends and frees the seat {#deployment/FR-434/S2}
- **GIVEN** `LANE_GATE_LIMIT_FLOOR` and `LANE_GATE_LIMIT_DEFAULT` of 2 seconds and a gate that sleeps for 60
- **WHEN** the run starts
- **THEN** it exits 124 with a line naming the 2-second limit and the seat's lock is gone

### Requirement: `deployment/FR-435` - the seats name each holder's age and limit

`lagrange-lane-gate REPO seats` and the busy refusal SHALL name for each
held seat its tree, client, start, age in minutes and limit. An entry that
finds a holder whose age is past its limit by more than 60 seconds SHALL
reclaim that seat as a dead holder's.

#### Scenario: a refusal shows the holders' ages {#deployment/FR-435/S1}
- **GIVEN** both seats held, started 30 and 200 minutes ago, each with a limit of 240 minutes
- **WHEN** a third run enters
- **THEN** it exits 75 and the refusal names both holders with `age 30 min` and `age 200 min` and `limit 240 min`

#### Scenario: a holder past its limit is reclaimed {#deployment/FR-435/S2}
- **GIVEN** seat 1 held by a live process started 100 minutes ago with a limit of 90 minutes, and seat 2 held within its limit
- **WHEN** a run enters
- **THEN** it takes seat 1 and stops seat 1's old unit
