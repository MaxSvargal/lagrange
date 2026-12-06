## ADDED Requirements

### Requirement: `testing/FR-2046` - each part of a partitioned lane records its own peak

The lane runner SHALL record each lane's peak resident memory, the `VmHWM` that `Gatehouse.Tests.Watch.cmd/3` hands to
`hwm:`, beside the durations store under the lane's name and its partition count, keeping the last five, and SHALL
record it also when the lane was killed at the cap of `testing/FR-904`, as the peak the kill read. The directory row
that `testing/FR-1305` reads SHALL stay as it is.

#### Scenario: two parts of one lane keep two rows {#testing/FR-2046/S1}
- **GIVEN** a full run whose `test` lane splits into 4 parts, `test-1of4` peaking at 1200 MB and `test-2of4` at 3900 MB
- **WHEN** the run ends
- **THEN** the store holds 1200 MB for `test` part 1 of 4 and 3900 MB for part 2 of 4, and the directory row still gets both peaks

#### Scenario: a killed part keeps its peak {#testing/FR-2046/S2}
- **GIVEN** a 100 MB cap and a part whose process grows past it
- **WHEN** the part is killed
- **THEN** the store holds that part's row with the peak the kill read

### Requirement: `testing/FR-2047` - an unpinned partition count keeps the largest recorded part under a share of the cap

When the lane table's `partitions/0`, `GATEHOUSE_TEST_PARTITIONS` and a numeric `tests: [partitions:]` are all unset,
the count of `testing/FR-1418` SHALL be the larger of the `:auto` count and the smallest count `n` with
`ceil(r * p / n) <= 0.8 * cap`, where `p` is the largest peak recorded for any part of the lane at its latest recorded
count `r` and `cap` is `Gatehouse.Tests.Watch.cap/0`. With no part recorded the count SHALL be the `:auto` count. The
count SHALL NOT exceed the lane's test files. A pinned count SHALL win as `testing/FR-1418` orders it.

#### Scenario: a part over the cap raises the next count {#testing/FR-2047/S1}
- **GIVEN** no pinned count, an `:auto` count of 4, a 4096 MB cap, and parts recorded at 4 of 4 whose largest peak is 5086 MB
- **WHEN** the next full run's lanes are built
- **THEN** the lane splits into 7 parts, as 4 * 5086 / 7 is under 3277 MB and 4 * 5086 / 6 is not

#### Scenario: a part near the cap raises the count before a kill {#testing/FR-2047/S2}
- **GIVEN** no pinned count, an `:auto` count of 4, a 4096 MB cap, and parts recorded at 6 of 6 whose largest peak is 3400 MB
- **WHEN** the next full run's lanes are built
- **THEN** the lane splits into 7 parts

#### Scenario: no record takes auto {#testing/FR-2047/S3}
- **GIVEN** no pinned count, an `:auto` count of 4, and no part recorded for the lane
- **WHEN** the full run's lanes are built
- **THEN** the lane splits into 4 parts

#### Scenario: a pinned count wins over the record {#testing/FR-2047/S4}
- **GIVEN** a lane table whose `partitions/0` returns 6 and parts recorded at 6 of 6 whose largest peak is 4370 MB
- **WHEN** the full run's lanes are built
- **THEN** the lane splits into 6 parts, and the warning of `testing/FR-2048` names 9 as the count the record asks for

### Requirement: `testing/FR-2048` - a part near or over the cap is a sizing fault with the next count

A full run SHALL warn, in its report and before any part is killed for it, of each part whose peak passed 80% of the
cap, naming the part, its peak, the cap and the count `testing/FR-2047` takes next. A part of a `:partitioned` lane killed
at the cap whose log names no failing test SHALL be run again as two halves of its test files, each under the same cap;
when both halves exit 0 and neither is killed, the lane SHALL count as passed and the report SHALL name a sizing fault
with the part, its peak, the cap and the next count. A half that is killed or fails SHALL keep the run red, naming the
lane, its peak and the cap as `testing/FR-904` does.

#### Scenario: a part near the cap warns {#testing/FR-2048/S1}
- **GIVEN** a 4096 MB cap and a run whose `test-3of6` peaks at 3500 MB and exits 0
- **WHEN** the run's report prints
- **THEN** the run is green and the report warns naming `test-3of6`, 3500 MB, 4096 MB and the next count

#### Scenario: a green part killed at the cap is a sizing fault {#testing/FR-2048/S2}
- **GIVEN** a 4096 MB cap and `test-4of6` killed at 4370 MB whose log names no failing test, and halves of its files that each peak under the cap and exit 0
- **WHEN** the run ends
- **THEN** the lane passes, and the report names a sizing fault for `test-4of6` at 4370 MB over 4096 MB with 9 as the next count

#### Scenario: a runaway half stays red {#testing/FR-2048/S3}
- **GIVEN** a 100 MB cap and a part killed at the cap whose half is killed again on its rerun
- **WHEN** the run ends
- **THEN** the run is red, naming the half, its peak and the cap
