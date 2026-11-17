## ADDED Requirements

### Requirement: `testing/FR-1123` - a gate's first failure stops its waiting heavy work and is reported at once

When a blocking lane or step of a push gate fails, the gate SHALL print its step, lane, file and first failing test, and SHALL write that failure to the run's record within 5 seconds of the lane or step ending, before the gate ends. From then on the gate SHALL start no heavy-tier lane in any step and SHALL take no further heavy-run turn (`testing/FR-935`, `testing/FR-1094`): a container scenario waiting for its turn SHALL leave the queue and SHALL be named as not run. Lanes and turns already running SHALL finish and record. `GATEHOUSE_KEEP_GOING=1` SHALL keep every lane and turn as `testing/FR-1073` does, except after a red of the prepush cheap stage, where `testing/FR-1308` applies.

#### Scenario: a unit lane fails while a scenario waits for its turn {#testing/FR-1123/S1}
- **GIVEN** a push gate with a failing unit lane, a running fake scenario holding the only turn and a second fake scenario waiting for it
- **WHEN** the unit lane ends
- **THEN** the failure line is printed and in the run record within 5 seconds, the running scenario finishes and records, and the waiting one never starts and is named as not run

#### Scenario: a failure beside the suites {#testing/FR-1123/S2}
- **GIVEN** a push gate whose static step beside the suites fails while a heavy-tier lane has not started
- **WHEN** the step ends
- **THEN** the heavy-tier lane does not start, and the summary and exit code are those of a run where the step failed

#### Scenario: keep going {#testing/FR-1123/S3}
- **GIVEN** the state of S1 with `GATEHOUSE_KEEP_GOING=1`
- **WHEN** the unit lane ends
- **THEN** the failure is still printed at once and both scenarios run

#### Scenario: keep going after a cheap red {#testing/FR-1123/S4}
- **GIVEN** the state of S1 where the failing step is a cheap prepush step, and `GATEHOUSE_KEEP_GOING=1`
- **WHEN** it ends
- **THEN** the failure prints at once and neither scenario starts

### Requirement: `testing/FR-1302` - a red step stops its reruns alone and names what it skipped

When the stop rule of `testing/FR-1073` holds, a step SHALL rerun failed tests alone (`testing/FR-1006`) in the order their lanes failed, and SHALL rerun no further failure once one test has failed alone. The step's summary row SHALL give the number of items it did not start and of failed tests it did not rerun, and its output SHALL name each of them with the lane whose failure stopped them. The failure report of `gates/FR-020`, where it is written, SHALL list them in `not_run`. With `GATEHOUSE_KEEP_GOING=1` the step SHALL start every item and rerun every failure as `testing/FR-1006` says.

#### Scenario: a confirmed failure ends the reruns {#testing/FR-1302/S1}
- **GIVEN** the stop rule, and two lanes that failed, the first with one test that fails again alone and the second with three failed tests
- **WHEN** the step reruns failures alone
- **THEN** only the first lane's test is rerun, the step fails naming it `fails alone`, and it names the second lane's three tests as not rerun, stopped by the first lane

#### Scenario: the summary row counts what did not start {#testing/FR-1302/S2}
- **GIVEN** the stop rule, and a step of 20 items at one lane at a time whose third item fails
- **WHEN** the step ends
- **THEN** no item started after the third, the summary row gives 17 items not started, and the output names all 17

#### Scenario: keep going reruns every failure {#testing/FR-1302/S3}
- **GIVEN** the lanes of S1 and `GATEHOUSE_KEEP_GOING=1`
- **WHEN** the step reruns failures alone
- **THEN** all four failed tests are rerun alone and none is named as not rerun

### Requirement: `testing/FR-1303` - a prediction is bounded by what was recorded

A file's prediction, after the scaling of `testing/FR-1244`, SHALL NOT exceed its largest recorded wall time times the configured factor, or, for a file with no recorded time, the largest recorded file time of its directory times that factor. The ratio of `testing/FR-1244` SHALL count only lanes predicted at or above the floor seconds of `testing/FR-1304`, so a lane's fixed start time does not scale its directory. A recorded test time below 1 ms SHALL count as 1 ms in the per-test median, so a file that has tests is never predicted at zero.

#### Scenario: the measured runaway is capped {#testing/FR-1303/S1}
- **GIVEN** a file whose last five recorded times are 370 s to 407 s, a factor of 2, and a directory whose last five lanes were predicted at 5 ms to 40 ms and ran about 1.7 s each
- **WHEN** the step predicts the file
- **THEN** no lane counts toward the ratio, the file is predicted at its recorded median, and neither it nor its item is predicted above 814 s

#### Scenario: the cap holds against a large ratio {#testing/FR-1303/S2}
- **GIVEN** a factor of 2, a file whose largest recorded time is 10 s, and a directory whose counted lanes give a ratio of 50
- **WHEN** the step predicts the file
- **THEN** it is predicted at 20 s

#### Scenario: a file with no row is capped by its directory {#testing/FR-1303/S3}
- **GIVEN** a factor of 2, and a new file with 400 tests in a directory whose per-test median is 50 ms and whose slowest recorded file took 8 s
- **WHEN** the step predicts the file
- **THEN** it is predicted at 16 s, not 20 s

#### Scenario: tests under a millisecond are not free {#testing/FR-1303/S4}
- **GIVEN** a directory whose recorded tests all ran in under 1 ms, and a new file there with 30 tests
- **WHEN** the step predicts the file
- **THEN** it is predicted at 30 ms, not 0

### Requirement: `testing/FR-1304` - an item is never empty and never below the floor

The cut of `testing/FR-1243` SHALL give a file predicted above the step's share an item of its own, and SHALL cut the other files of its directory and rank to the share. It SHALL make no item that names no file. It SHALL make no item of fewer than the `item_floor` files (default 4) that is also predicted below the `item_floor` seconds (default 20), except the last item of a directory and rank.

#### Scenario: the measured over-split {#testing/FR-1304/S1}
- **GIVEN** 113 files of one directory and rank, predicted at 150 s in all and none above 6 s, a share of 30 s and the default floor
- **WHEN** the queue is built
- **THEN** the directory has at most 8 items, none names no file, and each but the last holds at least 4 files or 20 predicted seconds

#### Scenario: one long file does not split its directory into single files {#testing/FR-1304/S2}
- **GIVEN** one file predicted at 400 s and 30 files at 3 s each in one directory and rank, and a share of 60 s
- **WHEN** the queue is built
- **THEN** the 400 s file is one item and the other 30 files are two items of at most 60 s, three items in all

#### Scenario: no item runs a whole suite {#testing/FR-1304/S3}
- **GIVEN** a directory of 10 files predicted below the floor seconds in all, and a share that would ask for more items than files
- **WHEN** the queue is built and its items run
- **THEN** one item holds all 10 files, and every item's command names at least one test file

### Requirement: `testing/FR-1305` - admission adds lanes while the host is idle

The admission of `testing/FR-1242` SHALL read the idle cores as their mean over the last `admission_window` seconds (default 5), not as one sample. A lane in the settle window SHALL count the cores its own processes used since it started, not one whole core. A lane's memory cost SHALL be the median peak resident memory recorded for its directory once one is recorded, and the configured fallback cost only before that.

#### Scenario: the measured stall admits {#testing/FR-1305/S1}
- **GIVEN** 16 cpus, a headroom of 2, memory to spare, one lane running and one waiting, and idle readings with a mean of 7 cores over the window whose last 1-second reading is 2
- **WHEN** admission rechecks
- **THEN** the waiting lane starts within one recheck

#### Scenario: a settling lane counts what it uses {#testing/FR-1305/S2}
- **GIVEN** a headroom of 2, a mean of 6 idle cores, and three lanes started within the settle window that each used 0.4 cores
- **WHEN** a fourth lane waits
- **THEN** it starts, as 6 less 1.2 less 1 leaves 3.8 cores

#### Scenario: a busy host still waits {#testing/FR-1305/S3}
- **GIVEN** a headroom of 2, one lane running and one waiting, and idle readings with a mean of 2 cores over the window whose last 1-second reading is 9
- **WHEN** admission rechecks
- **THEN** no lane starts, and the progress line gives 2 idle cores

#### Scenario: a recorded peak replaces the fallback cost {#testing/FR-1305/S4}
- **GIVEN** a fallback cost of 2 GB, 1.5 GB free above the reserve, one lane running, a waiting item of a directory whose lanes peaked at 600 MB, and a waiting item of a directory with no recorded peak
- **WHEN** admission rechecks with cores to spare
- **THEN** the first item starts and the second waits
