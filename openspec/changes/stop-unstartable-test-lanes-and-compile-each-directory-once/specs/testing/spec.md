## ADDED Requirements

### Requirement: `testing/FR-1328` - a lane that will not start does not wait for a slot

Once the stop of `testing/FR-1073` is set, the lane runner SHALL withdraw every lane that waits for admission from the slot pool, SHALL report each as `not_started` within 1 s, and SHALL let no lane take a slot after the stop is set. A lane whose predecessor ends after the stop SHALL ask for no slot. The set of lanes held back, the order lanes start in and what the run reports for them SHALL be those of `testing/FR-1073`, and `GATEHOUSE_KEEP_GOING=1` SHALL leave every lane waiting for its slot as before. Lanes of another run in the same pool SHALL keep their places.

#### Scenario: queued lanes report at once {#testing/FR-1328/S1}
- **GIVEN** a slot pool whose settle window is 30 s, one running lane that fails, and 60 more lanes queued behind it
- **WHEN** the running lane fails and sets the stop
- **THEN** each of the 60 lanes reports `not_started` within 1 s of the stop, none of them takes a slot, and the step names all 60 as not started

#### Scenario: a lane behind a predecessor asks for nothing {#testing/FR-1328/S2}
- **GIVEN** lane B that waits for lane A, its predecessor in one directory and rank, and a stop set while A runs
- **WHEN** A ends
- **THEN** B reports `not_started` at once and the pool never receives a take for B

#### Scenario: a take that arrives after the stop {#testing/FR-1328/S3}
- **GIVEN** a stop set before the last lane's take reaches the pool
- **WHEN** the run starts its plan
- **THEN** that lane also reports `not_started` within 1 s, and no lane of the run is left waiting in the pool

#### Scenario: keep-going still runs every lane {#testing/FR-1328/S4}
- **GIVEN** `GATEHOUSE_KEEP_GOING=1` and the run of S1
- **WHEN** the first lane fails
- **THEN** every queued lane waits for its slot and runs, and none reports `not_started`

#### Scenario: another run keeps its place {#testing/FR-1328/S5}
- **GIVEN** two runs in one slot pool, each with queued lanes, and a failure in the first
- **WHEN** the first run stops
- **THEN** only the first run's lanes leave the queue, and the second run's lanes are still queued in their order

### Requirement: `testing/FR-1329` - lanes held back by a red run compile no directory a second time

When the lane runner starts the lanes it held back on the same tree in the same run, it SHALL compile no lane directory again, and the first held-back lane SHALL start within 5 s of the rerun's start. A directory that the first pass compiled SHALL be compiled by no other step of the rerun. A failed compile in the first pass SHALL still start no lane, as `testing/FR-1229` requires.

#### Scenario: the rerun compiles nothing {#testing/FR-1329/S1}
- **GIVEN** a first pass that compiled lane directories A, B and C on one tree, failed a lane and held back lanes of A and B
- **WHEN** the held-back lanes run
- **THEN** no `mix compile` starts for A, B or C, and the first held-back lane starts within 5 s of the rerun's start

#### Scenario: a first-pass compile failure is final {#testing/FR-1329/S2}
- **GIVEN** the fixture of S1 with a compile error in directory C
- **WHEN** the lane runner runs it
- **THEN** no lane of C starts, the run fails naming C and its compiler output, and nothing is held back for a rerun

### Requirement: `testing/FR-1330` - lane directories with their own build compile side by side

The lane runner SHALL compile the lane directories of a run at the same time, up to `GATEHOUSE_COMPILE_JOBS` at once (4 when unset), SHALL compile directories that share one build path one after another, and SHALL start no lane until every compile has ended. A directory that fails to compile SHALL start none of the run's lanes, and the failure SHALL name every directory that failed with the compiler output of each, in the order of the lane table, whichever ended first. `testing/FR-1229` SHALL hold unchanged: each directory and build env compiles once.

#### Scenario: independent directories overlap {#testing/FR-1330/S1}
- **GIVEN** four lane directories with their own `_build`, each with a compile stub that takes 3 s
- **WHEN** the lane runner compiles them
- **THEN** the compiles end within 6 s in all, no more than 4 run at once, and no lane starts before the last has ended

#### Scenario: directories that share a build do not overlap {#testing/FR-1330/S2}
- **GIVEN** two lane directories whose builds are one `MIX_BUILD_PATH`, each with a 3 s compile stub
- **WHEN** the lane runner compiles them
- **THEN** one compile ends before the other starts

#### Scenario: the cap holds {#testing/FR-1330/S3}
- **GIVEN** six independent directories and `GATEHOUSE_COMPILE_JOBS=2`
- **WHEN** the lane runner compiles them
- **THEN** no more than 2 compiles run at once

#### Scenario: every failure is named, in table order {#testing/FR-1330/S4}
- **GIVEN** three directories where the third compile fails fast and the first fails slowly
- **WHEN** the lane runner compiles them
- **THEN** no lane starts, and the failure names the first and the third in that order with each one's compiler output

#### Scenario: one compile per directory {#testing/FR-1330/S5}
- **GIVEN** a lane table with two lanes in one directory and one build env
- **WHEN** the lane runner compiles
- **THEN** that directory compiles once
