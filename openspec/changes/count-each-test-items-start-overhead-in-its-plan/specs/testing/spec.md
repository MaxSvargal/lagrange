## ADDED Requirements

### Requirement: `testing/FR-1563` - a test item's planned cost includes its directory's start overhead

The `affected` step SHALL give each item a planned cost of its predicted ExUnit time plus the median of the last five start overheads recorded for its directory (`testing/FR-1332`), or none when none is recorded. The queue order and the wall bound of `testing/FR-1243` SHALL use the planned costs, and the merge of `testing/FR-1331` SHALL merge on them. A directory's merge floor SHALL be at least twice that median, also where that is above the 60 s of `testing/FR-1332`; a `merge_floor:` setting still replaces it.

#### Scenario: items whose overhead passes their tests merge {#testing/FR-1563/S1}
- **GIVEN** a directory with a recorded median start overhead of 60 s and four items predicted at 40 s each
- **WHEN** the step plans its queue
- **THEN** the four items become at most two items, and the planned cost of each is its predicted time plus 60 s

#### Scenario: the bound counts the overhead {#testing/FR-1563/S2}
- **GIVEN** a plan of 20 items predicted at 40 s each with a recorded median overhead of 60 s, run on 10 mean lanes with a wall time of 230 s
- **WHEN** the step judges its wall time
- **THEN** the bound is at least 200 s times the factor and the step prints no over-bound warning

#### Scenario: a directory with no record keeps its floor {#testing/FR-1563/S3}
- **GIVEN** a directory with no recorded overhead
- **WHEN** the step plans its queue
- **THEN** its floor is the `item_floor` of `testing/FR-1304` and the planned cost equals the prediction

### Requirement: `testing/FR-1564` - a test item's start overhead is recorded in phases

Each item of the `affected` step SHALL record, beside its start overhead, the seconds from the lane's start to the first line of its `test_helper.exs`, the seconds of the test kit's database setup, the rest of the helper, and the rest up to its first test, read from marks the lane prints to its log. An item whose log carries no marks SHALL record its overhead as one phase. The step's report SHALL print each phase's sum over the items.

#### Scenario: a kit lane records four phases {#testing/FR-1564/S1}
- **GIVEN** a lane log with the kit's four marks and a `Finished in` line
- **WHEN** the step records the item's start overhead
- **THEN** four phases are recorded and they sum to the overhead within one second

#### Scenario: a lane without marks records one phase {#testing/FR-1564/S2}
- **GIVEN** a lane log with a `Finished in` line and no marks
- **WHEN** the step records the item's start overhead
- **THEN** one phase equal to the overhead is recorded and the report prints it under that phase
