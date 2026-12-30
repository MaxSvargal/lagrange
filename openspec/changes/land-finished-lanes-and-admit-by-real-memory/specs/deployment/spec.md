## ADDED Requirements

### Requirement: `deployment/FR-12301` - a run is counted at the anonymous memory its gate used

The expected memory of a run of `lagrange-lane-gate REPO GATE`, wherever `deployment/FR-1586`, `deployment/FR-9174` and
`deployment/FR-9392` count its expected peak, SHALL come from the anonymous memory in the rows of
`LANE_GATE_LOGS/runs.tsv`, a row that holds none counting at its peak. It SHALL be the 95th percentile of the last 20
rows of the repository and gate, and never the single largest of three rows or more; with no such row, the 95th
percentile of the last 40 of the repository and the gate's kind once ten are recorded; else the fallback of
`deployment/FR-1586`. The growth still due of an admitted run SHALL be its expected memory less the anonymous memory of
its unit, and less the unit's `MemoryCurrent` when the unit's memory statistics do not read. The memory reserve, the
memory floor and the pressure bounds SHALL stay as they are.

#### Scenario: page cache is not counted {#deployment/FR-12301/S1}
- **GIVEN** `MemAvailable` of 9000 MB, a reserve of 4096 MB, and five recorded `precommit` runs with a peak of 6200 MB and 3300 MB anonymous
- **WHEN** a `precommit` bundle arrives with a seat free
- **THEN** it is admitted; with the same rows holding `-` for the anonymous memory it exits 75 with `under the peak 6200 MB`

#### Scenario: one odd run does not hold the next ones off {#deployment/FR-12301/S2}
- **GIVEN** `MemAvailable` of 9000 MB and five recorded `precommit` runs with 3300 MB anonymous, one of them 18369 MB
- **WHEN** a `precommit` bundle arrives with a seat free
- **THEN** it is admitted; with two runs of 18369 MB it exits 75 with `under the peak 18369 MB`

#### Scenario: an admitted run is owed its anonymous memory {#deployment/FR-12301/S3}
- **GIVEN** an admitted run expected at 6000 MB whose unit holds 5500 MB, 1000 MB of it anonymous, and `MemAvailable` of 12000 MB
- **WHEN** a `precommit` bundle whose gate used 3300 MB arrives
- **THEN** it exits 75 with `less 5000 MB still due to admitted runs`

### Requirement: `deployment/FR-12302` - a landing waits for the host before every lane check

The mix of a loop host (`deployment/FR-1676`) SHALL ask the first check host again with `--wait` for a run of class
`land` that no check host took, so the landing waits there as `coding-loop/FR-2229` says instead of asking anew. While
an attached landing waits for the host, every lane claim of any other repository of the account SHALL be refused with
`a landing of REPO waits for the host and goes first`, for at most `LANE_GATE_LAND_HOLD_S` seconds (default 1800) from
the start of that wait. A run that holds a seat SHALL go on.

#### Scenario: a lane of another repository lets the landing in {#deployment/FR-12302/S1}
- **GIVEN** a landing of `demo` that waits for the memory of the host
- **WHEN** a lane claim of `other`, the same account's, arrives
- **THEN** it exits 75 with `a landing of demo waits for the host and goes first`, and once the landing has ended a lane claim of `other` runs

#### Scenario: the hold ends {#deployment/FR-12302/S2}
- **GIVEN** the landing of S1 with `LANE_GATE_LAND_HOLD_S=0`
- **WHEN** a lane claim of `other` arrives
- **THEN** it runs

#### Scenario: a landing command asks to wait {#deployment/FR-12302/S3}
- **GIVEN** a loop host whose check host refuses the first claim
- **WHEN** `mix test` runs with `LAGRANGE_MIX_CLASS=land`, then with no class
- **THEN** the landing's second claim carries `--wait`, and no claim of the lane's does
