## MODIFIED Requirements

### Requirement: `deployment/FR-12301` - a run is counted at the anonymous memory its gate used

The expected memory of a run of `lagrange-lane-gate REPO GATE`, wherever `deployment/FR-1586`, `deployment/FR-9174` and
`deployment/FR-9392` count its expected peak, SHALL come from the anonymous memory in the rows of
`LANE_GATE_LOGS/runs.tsv`, a row that holds none counting at its peak. It SHALL be the 95th percentile of the last 20
rows of the repository and gate, and never the single largest of three rows or more; with no such row, the 95th
percentile of the last 40 of the repository and the gate's kind once ten are recorded; for a light gate then the 95th
percentile of the repository's last 40 light runs of any kind that ended by themselves, once ten are recorded, or that
of the rows its own kind has when it is more; else the fallback of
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

#### Scenario: the first run of a kind counts as the repository's light runs {#deployment/FR-12301/S4}
- **GIVEN** `MemAvailable` of 5000 MB, no row of `precommit`, and ten whole `files` runs of 1100 MB beside cut ones and a prepush
- **WHEN** a `precommit` bundle arrives with a seat free
- **THEN** it exits 75 with `under the peak 1100 MB`; with nine such rows, or for a prepush, it counts at the fallback; and where the kind's one row is a cut run it counts at 6144 MB

### Requirement: `deployment/FR-12307` - a run cut before its end counts at the fallback of its gate at least

A run whose unit the host ended for memory SHALL hold `Finished with result: oom-kill` in its log and 1 in the OOM column
of its row, so that `stats` (`deployment/FR-9335`) counts it.

Where `deployment/FR-12301` reads the rows of `LANE_GATE_LOGS/runs.tsv`, a row whose OOM column holds `-`, which is a run that ended before its unit read its own cost, or a number over 0 SHALL count at its recorded memory or at the fallback of `deployment/FR-1586` for its gate, whichever is larger. A row of a run that ended by itself, and a row without that column, SHALL count as before.

#### Scenario: cut runs do not lower the expected memory {#deployment/FR-12307/S1}
- **GIVEN** `MemAvailable` of 9000 MB and five recorded `precommit` runs with 3300 MB anonymous and `-` or 1 in the OOM column
- **WHEN** a `precommit` bundle arrives with a seat free
- **THEN** it exits 75 with `under the peak 6144 MB`; with 7000 MB in those rows it says `under the peak 7000 MB`

#### Scenario: a run that ended by itself counts as recorded {#deployment/FR-12307/S2}
- **GIVEN** the same memory and rows with 0 in the OOM column
- **WHEN** a `precommit` bundle arrives with a seat free
- **THEN** it is admitted

#### Scenario: a run the host ended for memory is named {#deployment/FR-12307/S3}
- **GIVEN** a `precommit` whose unit ends with the result `oom-kill`, and one whose unit ends with `timeout`, both with exit 1 and no cost of their own
- **WHEN** their rows are written
- **THEN** the first holds 1 in its OOM column and its log names the result, the second holds `-`, and `stats` says `1 OOM-killed`
