## ADDED Requirements

### Requirement: `testing/FR-1423` - a failure that passes alone at once resumes the lanes

Under the stop rule of `testing/FR-1073`, when a lane ends with named failed tests, the lane runner SHALL rerun those tests alone at once, as `testing/FR-1006` says, while its running lanes go on, and SHALL admit no lane until those reruns end. When every rerun passes, the runner SHALL resume admitting lanes in the same pass, compiling nothing again, and the tests SHALL be reported `passes alone`. When a rerun fails, the stop of `testing/FR-1073` and the withdrawal of `testing/FR-1328` SHALL take effect, and the reruns after the last running lane ends (`testing/FR-1302`) SHALL decide the verdict as they do without this requirement.

#### Scenario: a load failure lets the held lanes start at once {#testing/FR-1423/S1}
- **GIVEN** a step of 6 lanes at 2 lanes at a time whose first lane fails one test that passes when run alone, while the second lane runs for 30 s more
- **WHEN** the step runs
- **THEN** the third lane starts before the second lane ends, no second pass starts, no directory is compiled twice, and the step is warned naming the test as passing alone

#### Scenario: a test that fails alone still stops {#testing/FR-1423/S2}
- **GIVEN** the step of S1 whose failed test also fails when run alone
- **WHEN** the step runs
- **THEN** no lane starts after the first lane fails, the waiting lanes are reported not started, the test is rerun alone after the second lane ends, and the step fails naming the test as failing alone

#### Scenario: keep going is unchanged {#testing/FR-1423/S3}
- **GIVEN** the step of S2 with `GATEHOUSE_KEEP_GOING=1`
- **WHEN** the step runs
- **THEN** every lane starts as `testing/FR-1073` says, and the failed test is rerun alone after the last lane ends

### Requirement: `testing/FR-1424` - the suites step names where its time went before its first lane

The suites step SHALL report the seconds from its start to the end of its selection, of the shared build's compile, of the lane directories' compiles and of the first lane's admission. Its progress line SHALL name, for each waiting lane, what it waits for: its directory's compile, a build writer and the package it waits on, or a slot and the reason the pool gave (cores, memory, the cap or a heavy-run turn).

#### Scenario: a lane waiting for its directory says so {#testing/FR-1424/S1}
- **GIVEN** a step of 2 lanes in one directory whose compile is held for 3 s, with a progress interval of 1 s
- **WHEN** the step runs
- **THEN** a progress line names both lanes as waiting for that directory's compile, and none names them as waiting for a slot

#### Scenario: the phases add up {#testing/FR-1424/S2}
- **GIVEN** a step with a selection held for 1 s, a shared build compile held for 2 s and a directory compile held for 2 s
- **WHEN** the step ends
- **THEN** its report prints the four phase times, and their sum is within 1 s of the time from the step's start to its first lane's start
