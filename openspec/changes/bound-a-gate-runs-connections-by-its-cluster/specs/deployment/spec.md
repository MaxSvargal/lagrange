## ADDED Requirements

### Requirement: `deployment/FR-581` - the host gives each lane-gate seat its share of the cluster's connections

The `loop_host` play SHALL write `GATEHOUSE_DB_CONNECTIONS` into `lane-gate.env` for every lane-gate row, set to the cluster's `max_connections` less its reserve, less the loop database's limit and the stagings' pools (the figures of `deployment/FR-376`), divided by the sum of `LANE_GATE_SEATS` over the host's lane-gate rows, and at least `lagrange_loop_heavy_runs`, rounded down. A host whose share is below `lagrange_loop_db_gate_need` SHALL be refused before any command runs, with the same refusal as `deployment/FR-376`, naming each figure and `lagrange_loop_db_max_connections`. An inventory value of `lagrange_loop_lane_gate_db_connections` SHALL replace the computed share.

#### Scenario: the defaults give each of two seats 66 {#deployment/FR-581/S1}
- **GIVEN** one account of 16 turns, no staging, one lane-gate row of 2 seats, and the role's defaults (`max_connections` 200, reserve 20)
- **WHEN** the declaration loads and the play renders `lane-gate.env`
- **THEN** the file holds `GATEHOUSE_DB_CONNECTIONS="66"`, the figure of 200 less 20 less a loop database of 48, over 2

#### Scenario: a second repository's seats divide the same cluster {#deployment/FR-581/S2}
- **GIVEN** the same host with a second lane-gate row of 2 seats
- **WHEN** the play renders `lane-gate.env` for either row
- **THEN** it holds 33, and with `lagrange_loop_lane_gate_db_connections: 12` it holds 12

#### Scenario: a share under a gate's need is refused {#deployment/FR-581/S3}
- **GIVEN** the same host with 6 lane-gate seats and `lagrange_loop_db_max_connections: 100`
- **WHEN** the declaration loads
- **THEN** it is refused naming a share of 5 under the need of 16, the loop database's 48, the reserve 20, 6 seats and `lagrange_loop_db_max_connections`

### Requirement: `deployment/FR-582` - a lane-gate entry's wall time counts from its start

A lane-gate entry with a wall time SHALL take its deadline, the start of the entry plus the wall time, before it reads the bundle, and SHALL arm its watchdog then. A run's unit SHALL carry `RuntimeMaxSec` of the time left to the deadline plus `LANE_GATE_GRACE_S`. An entry that reaches its deadline before its unit exists SHALL write `lane-gate: seat N of REPO ran over its wall time of S s; stopped` where a seat exists, or to its standard error where none does, and exit 124 within the grace, with no process of it left, whichever step it was in. The claim lock's own bound SHALL stay.

#### Scenario: a hung fetch before the unit ends at the wall time {#deployment/FR-582/S1}
- **GIVEN** a precommit entry with a wall time of 2 s and a grace of 6 s, a bundle on its standard input, a seat's clone whose `git fetch` never returns, and a client reading its output
- **WHEN** the entry starts
- **THEN** within 8 s the client's output ends with the wall time line and end of file, the client gets exit 124, no `systemd-run` ran, no process of the entry or its fetch remains and the seat's lock is gone

#### Scenario: a client that never closes stdin ends at the wall time {#deployment/FR-582/S2}
- **GIVEN** a precommit entry with a wall time of 2 s and a grace of 6 s whose standard input stays open and empty
- **WHEN** the entry starts
- **THEN** within 8 s it exits 124 with the wall time line on its standard error, and no process of it remains

#### Scenario: the unit gets the time that is left {#deployment/FR-582/S3}
- **GIVEN** a precommit entry with a wall time of 10 s and a grace of 6 s whose fetch takes 3 s, and a fake `systemd-run` that records its arguments
- **WHEN** the entry reaches the unit
- **THEN** the recorded `RuntimeMaxSec` is between 12 and 13, not 16
