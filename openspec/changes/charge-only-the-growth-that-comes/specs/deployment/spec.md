## MODIFIED Requirements

### Requirement: `deployment/FR-12301` - a run is counted at the anonymous memory its gate used

The expected memory of a run of `lagrange-lane-gate REPO GATE`, wherever `deployment/FR-1586`, `deployment/FR-9174` and
`deployment/FR-9392` count its expected peak, SHALL come from the anonymous memory in the rows of
`LANE_GATE_LOGS/runs.tsv`, a row that holds none counting at its peak. It SHALL be the 95th percentile of the last 20
rows of the repository and gate; with no such row, the 95th
percentile of the last 40 of the repository and the gate's kind once ten are recorded; for a light gate then the 95th
percentile of the repository's last 40 light runs of any kind that ended by themselves, once ten are recorded, or that
of the rows its own kind has when it is more; else the fallback of
`deployment/FR-1586`. None of these percentiles SHALL be the single largest of three rows or more. The growth still due of an admitted run SHALL be its expected memory less the anonymous memory of
its unit, and less the unit's `MemoryCurrent` when the unit's memory statistics do not read. The memory reserve, the
memory floor and the pressure bounds SHALL stay as they are.

#### Scenario: page cache is not counted {#deployment/FR-12301/S1}
- **GIVEN** `MemAvailable` of 9000 MB, a reserve of 4096 MB, and five recorded `precommit` runs with a peak of 6200 MB and 3300 MB anonymous
- **WHEN** a `precommit` bundle arrives with a seat free
- **THEN** it is admitted; with the same rows holding `-` for the anonymous memory it exits 75 with `under the peak 6200 MB`

#### Scenario: one odd run does not hold the next ones off {#deployment/FR-12301/S2}
- **GIVEN** `MemAvailable` of 9000 MB and five recorded `precommit` runs with 3300 MB anonymous, one of them 18369 MB
- **WHEN** a `precommit` bundle arrives with a seat free
- **THEN** it is admitted; with two runs of 18369 MB it exits 75 with `under the peak 18369 MB`; and both hold for the first run of a gate whose kind has 19 such rows under other gates

#### Scenario: an admitted run is owed its anonymous memory {#deployment/FR-12301/S3}
- **GIVEN** an admitted run expected at 6000 MB whose unit holds 5500 MB, 1000 MB of it anonymous, and `MemAvailable` of 12000 MB
- **WHEN** a `precommit` bundle whose gate used 3300 MB arrives
- **THEN** it exits 75 with `less 5000 MB still due to admitted runs`

#### Scenario: the first run of a kind counts as the repository's light runs {#deployment/FR-12301/S4}
- **GIVEN** `MemAvailable` of 9000 MB, no row of `precommit`, and ten whole light runs of 5200 MB beside a cut one of 5000 MB and a heavy step
- **WHEN** a `precommit` bundle arrives with a seat free
- **THEN** it exits 75 with `under the peak 5200 MB`; with nine such rows it says 6144 MB, a heavy gate says 8192 MB, and a run of the kind of the cut one says 6144 MB
