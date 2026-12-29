## ADDED Requirements

### Requirement: `testing/FR-1361` - a recorded test time carries the load it ran under

Each recorded time of a test file, a test, a lane and a prediction row SHALL be stored with the load factor at its end, the one-minute load over the seat's CPUs and at least 1, or 1 where the load cannot be read. The store's typical time of a row SHALL be the median of its times each divided by its factor. A row that holds a factored sample SHALL ignore its unfactored samples, and a row with none SHALL read its unfactored samples as before.

#### Scenario: a loaded sample counts at its work {#testing/FR-1361/S1}
- **GIVEN** a file recorded at 100 s with a load of 8 on 16 CPUs, 300 s with a load of 48 on 16 CPUs and 110 s with a load of 4 on 16 CPUs
- **WHEN** its typical time is read
- **THEN** it is 100 s, the median of 100, 100 and 110 s

#### Scenario: old samples give way to the first factored one {#testing/FR-1361/S2}
- **GIVEN** a row with four unfactored samples of 500 s and then one factored sample of 120 s at factor 1
- **WHEN** its typical time is read
- **THEN** it is 120 s

#### Scenario: an unreadable load counts as no load {#testing/FR-1361/S3}
- **GIVEN** a seat whose load cannot be read and a file that ran 90 s
- **WHEN** the file's time is recorded and read
- **THEN** the sample's factor is 1 and the typical time is 90 s

### Requirement: `testing/FR-1362` - a step predicts its wall time at the current load

A test step's start line SHALL print its predicted wall time as the typical times scaled by the current load factor, and SHALL name that factor. The directory ratio of `testing/FR-1244` SHALL compare each lane's actual time divided by its load factor with its prediction.

#### Scenario: the start line names the factor {#testing/FR-1362/S1}
- **GIVEN** items whose typical times give a predicted wall of 400 s and a current load factor of 2.5
- **WHEN** the step starts
- **THEN** its start line gives about 1000 s and names the factor 2.5

#### Scenario: a slow lane on a loaded host is not a miss {#testing/FR-1362/S2}
- **GIVEN** a lane predicted at 100 s that ran 300 s at a load factor of 3, and a prediction factor of 2
- **WHEN** the lane ends
- **THEN** no prediction miss is named and the directory's next ratio reads 1.0 from that row

### Requirement: `testing/FR-1364` - the duration store reports the load of its samples

`mix gatehouse.durations` SHALL print, for each row, its typical time, the median of its raw times and the median factor of its samples, and `--loaded` SHALL list only the rows whose every sample was taken above a factor of 2.

#### Scenario: the report shows raw and typical times {#testing/FR-1364/S1}
- **GIVEN** the row of `testing/FR-1361/S1`
- **WHEN** `mix gatehouse.durations` runs
- **THEN** its line shows a typical time of 100 s, a raw median of 110 s and a median factor of 1.0

#### Scenario: loaded rows are listed {#testing/FR-1364/S2}
- **GIVEN** one row whose three samples had factors 2.5, 3 and 4, and one with factors 1, 3 and 3
- **WHEN** `mix gatehouse.durations --loaded` runs
- **THEN** it lists the first row and not the second
