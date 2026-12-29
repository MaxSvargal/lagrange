## ADDED Requirements

### Requirement: `testing/FR-1331` - small items of one directory run in one BEAM

After the queue of `testing/FR-1243` is built, items of one directory with the same kind (pooled, fixed partition or machine-global) and the same build environment whose predicted time is below the directory's floor (`testing/FR-1332`) SHALL be merged, across ranks, into items of at most the floor's predicted time. A merged item SHALL hold the files of its parts, in the order of their ranks (`testing/FR-1073`), and SHALL start at the lowest rank among its files. An item of the predicted floor or more, and an item of a different kind or environment, SHALL be left as it is. A failure in a merged item SHALL name the file and the rank of that file, not the rank of the item, in the step result and the failure report.

#### Scenario: three ranks of one directory become one item {#testing/FR-1331/S1}
- **GIVEN** directory D with files ranked r1, r2 and r3 whose predicted times sum to 12 s, and a floor of 30 s
- **WHEN** the queue is built
- **THEN** D yields one item holding the three files in rank order, started at rank 1

#### Scenario: a failure names its own rank {#testing/FR-1331/S2}
- **GIVEN** the merged item of S1 in which the r3 file fails
- **WHEN** the step ends
- **THEN** the result names the r3 file and rank 3, and the other two files are recorded as passed

#### Scenario: what must not merge stays apart {#testing/FR-1331/S3}
- **GIVEN** directory D with a machine-global file of 2 s, a pooled file of 2 s, a pooled file of 40 s and a floor of 30 s, and directory E with a pooled file of 2 s
- **WHEN** the queue is built
- **THEN** the four items stay four, none holds files of both D and E, and no item merges a machine-global file with a pooled one

#### Scenario: a merge never lifts an item over the floor {#testing/FR-1331/S4}
- **GIVEN** directory D with five items of 12 s at ranks 1 to 5 and a floor of 30 s
- **WHEN** the queue is built
- **THEN** D yields three items, none predicted above 30 s unless one part alone was, and every file is in exactly one item

#### Scenario: an earlier red still comes first {#testing/FR-1331/S5}
- **GIVEN** a merged item holding a rank 0 file and a rank 4 file, and a separate item of rank 2
- **WHEN** the queue is ordered
- **THEN** the merged item starts before the rank 2 item

### Requirement: `testing/FR-1332` - the merge floor is a measured start overhead

The step SHALL record each item's start overhead, the lane's wall time less the ExUnit time it printed, under its directory, and its report SHALL print that overhead for every item and the number of items under 10 s of ExUnit time. The floor of `testing/FR-1331` for a directory SHALL be ten times the median of its last five recorded overheads, at least 10 s and at most 60 s, or, with no record, the `item_floor` seconds of `testing/FR-1304`. A `merge_floor:` setting of seconds SHALL replace it.

#### Scenario: the floor follows the measured start {#testing/FR-1332/S1}
- **GIVEN** a directory whose last five overheads are 1, 2, 2, 3 and 9 s, one at 20 s, and one with none recorded and an `item_floor` of 20 s
- **WHEN** the queue is built
- **THEN** the first floor is 20 s, ten times the median of 2 s, and the second is 20 s

#### Scenario: the floor is held between bounds {#testing/FR-1332/S2}
- **GIVEN** directories with a median overhead of 0.4 s and of 25 s
- **WHEN** the floors are read
- **THEN** they are 10 s and 60 s

#### Scenario: the report prints the overhead {#testing/FR-1332/S3}
- **GIVEN** a step of three items that ran 3 s, 40 s and 5 s of ExUnit time in lane walls of 5 s, 42 s and 7 s
- **WHEN** the step ends
- **THEN** its report prints an overhead of 2 s for each item and `2 items under 10 s`, and the store holds three overhead rows

#### Scenario: a setting replaces the measure {#testing/FR-1332/S4}
- **GIVEN** `merge_floor: 45` in the project's settings and a recorded median overhead of 2 s
- **WHEN** the floors are read
- **THEN** every directory's floor is 45 s
