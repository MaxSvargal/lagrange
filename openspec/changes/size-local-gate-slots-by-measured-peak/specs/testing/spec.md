## ADDED Requirements

### Requirement: `testing/FR-1310` - a gate run records the peak memory of its process tree

When a gate run that held a gate slot ends with exit 0 or 1, it SHALL append one row to the machine's slot state naming the gate, its wall seconds and the peak resident memory of the run's process tree, the gate process and every process it started, read at least every 2 s. A run that ends by a signal or with another exit code SHALL append no row.

#### Scenario: a run records its tree, not its largest process {#testing/FR-1310/S1}
- **GIVEN** a gate run whose own process stays near 400 MB and which starts two children of 600 MB each that run together for 10 s
- **WHEN** it ends with exit 0
- **THEN** one row names the gate and a peak of at least 1,500 MB

#### Scenario: a killed run leaves no row {#testing/FR-1310/S2}
- **GIVEN** a gate run killed by SIGKILL
- **WHEN** the next run reads the slot state
- **THEN** it finds no row from the killed run

### Requirement: `testing/FR-1311` - a gate slot reserves the memory its gate was measured to use

The memory one gate slot reserves SHALL be 1.5 times the median peak of the last 5 rows of that gate on this machine, rounded up to the next 0.5 GiB, and 6 GiB while fewer than 3 rows exist; `GATEHOUSE_GATE_SLOT_GIB` set to a positive number SHALL replace it. The pool size SHALL be the larger of 1 and the smaller of the cores over 4 and the free memory over that reservation, and `GATEHOUSE_GATE_SLOTS` SHALL still set the count outright. A waiting run SHALL print the reservation and whether it is measured, set or the default.

#### Scenario: a measured gate fits three slots {#testing/FR-1311/S1}
- **GIVEN** a machine with 14 cores and 9 GiB free, and 5 `precommit` rows with peaks of 1.5, 1.7, 1.8, 1.9 and 2.0 GiB
- **WHEN** the pool size is read for `precommit`
- **THEN** a slot reserves 3 GiB and the pool holds 3 slots

#### Scenario: too few rows keep the default {#testing/FR-1311/S2}
- **GIVEN** the machine of S1 with 2 `precommit` rows of 1.8 GiB
- **WHEN** the pool size is read
- **THEN** a slot reserves 6 GiB, the pool holds 1 slot, and a waiting run prints `6 GiB a slot (default)`

#### Scenario: a heavier gate gets bigger slots {#testing/FR-1311/S3}
- **GIVEN** the machine of S1 with 5 `prepush` rows whose median peak is 4 GiB
- **WHEN** the pool size is read for `prepush`
- **THEN** a slot reserves 6 GiB and the pool holds 1 slot

#### Scenario: the settings win {#testing/FR-1311/S4}
- **GIVEN** the rows of S1 and `GATEHOUSE_GATE_SLOT_GIB=4`, and then also `GATEHOUSE_GATE_SLOTS=2`
- **WHEN** the pool size is read each time
- **THEN** it is 2 slots of 4 GiB the first time, with `set` in the waiting line, and 2 slots the second
