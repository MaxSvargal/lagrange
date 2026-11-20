## ADDED Requirements

### Requirement: `testing/FR-1418` - a full run splits a partitioned lane by a declared count, not by its start reading

When `Gatehouse.Tests.Lanes.side_by_side_lanes/2` builds the lanes of a
full run, the partition count of each `:partitioned` lane SHALL be the
first of: the lane table's `partitions/0`, the `GATEHOUSE_TEST_PARTITIONS`
variable, and the `tests: [partitions:]` setting of `.gatehouse.exs`; with
none of them set, the count SHALL be that of `:auto`. `:auto` SHALL be
the seat's CPUs (`Gatehouse.HeavyRun.Seat.cpus/0`) divided by the host's
heavy seats, rounded down and held between 2 and 8, where the host's
heavy seats are those of `GATEHOUSE_HOST_HEAVY_RUNS`, else the product's
heavy seats (`Gatehouse.HeavyRun.count/0`). The count SHALL NOT depend on
the idle cores read when the run starts. `Gatehouse.Tests.Settings` SHALL
refuse a `partitions:` value that is neither a positive integer nor
`:auto`, naming the key and the value.

#### Scenario: a busy start still splits the lane {#testing/FR-1418/S1}
- **GIVEN** a lane table with one `:partitioned` lane `test` and no count set anywhere, a seat of 16 CPUs, 2 host heavy seats, and a CPU reading that plans one lane at once
- **WHEN** the full run's lanes are built
- **THEN** the lane becomes `test-1of8` to `test-8of8`, each with `--partitions 8` in its arguments and its own `MIX_TEST_PARTITION` from 1 to 8

#### Scenario: the first declared count wins {#testing/FR-1418/S2}
- **GIVEN** `tests: [partitions: 3]` in `.gatehouse.exs` and `GATEHOUSE_TEST_PARTITIONS=5`
- **WHEN** the full run's lanes are built, once with a table without `partitions/0` and once with a table whose `partitions/0` returns 2
- **THEN** the lane has 5 partitions the first time and 2 the second

#### Scenario: auto is held between 2 and 8 {#testing/FR-1418/S3}
- **GIVEN** `tests: [partitions: :auto]`
- **WHEN** the count is taken for a seat of 4 CPUs with 4 host heavy seats, and for a seat of 64 CPUs with 1
- **THEN** the count is 2 the first time and 8 the second

#### Scenario: a count of one runs the lane unsplit {#testing/FR-1418/S4}
- **GIVEN** `tests: [partitions: 1]`
- **WHEN** the full run's lanes are built
- **THEN** the lane runs once as `test`, without `--partitions` and without `MIX_TEST_PARTITION`

#### Scenario: a bad value is refused {#testing/FR-1418/S5}
- **GIVEN** `tests: [partitions: 0]` in `.gatehouse.exs`
- **WHEN** the settings are read
- **THEN** the read fails with a message naming `partitions` and `0`

### Requirement: `testing/FR-1419` - a lane's environment carries the cases it starts with

Each lane that `Gatehouse.Tests.Lanes` starts SHALL carry
`GATEHOUSE_LANE_CASES` in its environment, equal to the `--max-cases`
value of the arguments it starts with, after any resize at its admission.
When the lane table pins a case total, each partition of a partitioned
lane SHALL be planned with that total divided by the lane's partition
count, rounded down and at least 1, and not with the total divided by the
lanes at once of the start reading.

#### Scenario: the variable matches the admitted cases {#testing/FR-1419/S1}
- **GIVEN** a lane table that pins no case total and a fixture lane whose one test writes `GATEHOUSE_LANE_CASES` to a file
- **WHEN** the pool admits the lane with 6 cases and the lane runs
- **THEN** the lane's arguments carry `--max-cases 6` and the file holds `6`

#### Scenario: a pinned total is spread over the partitions {#testing/FR-1419/S2}
- **GIVEN** a lane table whose `cases/0` returns 32, a `:partitioned` lane with 8 partitions, and a start reading that plans 2 lanes at once
- **WHEN** the full run's lanes are built
- **THEN** each partition's arguments carry `--max-cases 4` and its environment `GATEHOUSE_LANE_CASES=4`

### Requirement: `testing/FR-1420` - the lane pool holds lanes at the seat's load ceiling

While at least one of its lanes runs, the lane pool of
`Gatehouse.Tests.Lanes` SHALL admit no further lane when
`Gatehouse.HeavyRun.Seat.over/2` reports the seat's load at or above
`Gatehouse.HeavyRun.Seat.ceiling/1`, whatever its idle cores, memory or
pinned lanes at once say. When none of its lanes runs, it SHALL admit one
lane whatever the load. While it holds a lane for the ceiling, its
progress line SHALL carry the reason `Gatehouse.HeavyRun.Seat.over/2`
gives. The pool SHALL NOT change the ceiling, the load per CPU or any
seat count.

#### Scenario: a second lane waits for the load to fall {#testing/FR-1420/S1}
- **GIVEN** a pool of 4 free slots, one lane running, and the load override set to 25 under a ceiling of 24
- **WHEN** a second lane asks for a slot, and the override is then set to 10
- **THEN** the second lane is not admitted while the load is 25, the progress line names `load 25 over ceiling 24`, and the lane is admitted after the load reads 10, with the ceiling still 24

#### Scenario: the first lane starts over the ceiling {#testing/FR-1420/S2}
- **GIVEN** no lane running and the load override set to 40 under a ceiling of 24
- **WHEN** the first lane asks for a slot
- **THEN** the lane is admitted

### Requirement: `testing/FR-1421` - a full run reports each partition and the merged lane

In a full run, `Gatehouse.Tests.Lanes` SHALL print each lane's totals line
as the lane ends, whatever the gate that runs it. A partition's line SHALL
count the test files of that partition alone and SHALL add the async and
sync seconds of its ExUnit result line. When every partition of a
partitioned lane has ended or been stopped, it SHALL print one line for
the lane with: the partition count, the tests and failures summed over its
partitions, the partitions stopped before their end, the sum of their wall
seconds, and the slowest and fastest partition with their wall seconds. A
partition that ends red SHALL fail the step, and the step's report SHALL
name that partition and a command that reruns it alone, with its
`MIX_TEST_PARTITION` value and `--partitions` count.

#### Scenario: a green partitioned lane is reported {#testing/FR-1421/S1}
- **GIVEN** a fixture product whose lane `test` has 3 partitions over six test files, run by `mix gatehouse.lanes` with no gate
- **WHEN** the run ends
- **THEN** the log holds one line for each of `test-1of3` to `test-3of3` with its own file counts and async and sync seconds, and one line for `test` with 3 partitions, the summed tests, 0 failures, 0 stopped, the slowest and the fastest partition

#### Scenario: a red partition names its rerun {#testing/FR-1421/S2}
- **GIVEN** the same fixture with one failing test in a file of partition 2
- **WHEN** the run ends
- **THEN** the step exits non-zero, its report names `test-2of3` and `MIX_TEST_PARTITION=2 mix test --partitions 3`, and the line for `test` counts at least 1 failure and every stopped partition
