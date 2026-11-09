## ADDED Requirements

### Requirement: `gates/FR-019` - a loop or reference run keeps going after a failure

When `GATEHOUSE_LOOP=1` or `GATEHOUSE_REFERENCE=1` is set, the stop rule of
`testing/FR-1073` SHALL be off: a lane that fails SHALL stop no other lane,
and a step that fails SHALL stop no other step whose prerequisites passed.
Each lane and step that did not run for want of a prerequisite SHALL be named
in the report of `gates/FR-020` as `not_run`, with the prerequisite. With
neither variable set the stop rule SHALL hold as `testing/FR-1073` says.
`GATEHOUSE_KEEP_GOING=1` SHALL keep every lane going on any machine, and
`GATEHOUSE_KEEP_GOING=0` SHALL restore the stop rule on a loop or reference
run. A step that cannot run for want of a tool or service SHALL end
`environment` (`testing/FR-1059`) and stop the run before any lane, as it
does today.

#### Scenario: a loop run shows every failing lane {#gates/FR-019/S1}
- **GIVEN** `GATEHOUSE_LOOP=1` and a step with three lanes of which the first and third fail
- **WHEN** the step runs at one lane at a time
- **THEN** all three lanes run and the report lists the failures of the first and the third

#### Scenario: a person's local run still stops {#gates/FR-019/S2}
- **GIVEN** neither `GATEHOUSE_LOOP` nor `GATEHOUSE_REFERENCE` nor `GATEHOUSE_KEEP_GOING` set, and the same three lanes
- **WHEN** the step runs
- **THEN** the third lane does not start and the step names it

#### Scenario: the opt-out restores the stop {#gates/FR-019/S3}
- **GIVEN** `GATEHOUSE_REFERENCE=1` and `GATEHOUSE_KEEP_GOING=0`
- **WHEN** the first lane fails
- **THEN** the next lane does not start

#### Scenario: a step behind a failed prerequisite is named, not run {#gates/FR-019/S4}
- **GIVEN** `GATEHOUSE_LOOP=1` and a step that needs `compile`, which fails
- **WHEN** the gate runs
- **THEN** every step that does not need `compile` runs, the dependent step does not, and the report lists it in `not_run` naming `compile`

### Requirement: `gates/FR-020` - every gate run writes one failure report

Every gate run SHALL write `tmp/gatehouse/failures.json` at the repository
root and SHALL keep the last twenty reports beside it
(`tmp/gatehouse/failures/<UTC time>-<tree hash>.json`). The report SHALL hold:
the gate name, the head and the tree hash; the mode (`keep_going` or
`fail_fast`); the machine (online cpus, online schedulers, operating system,
`GATEHOUSE_REFERENCE` and `GATEHOUSE_HERMETIC` as set); the test database's
settings when a database was used (server version, `fsync`,
`max_connections`, whether the role is a superuser); for each failure, the
step, the lane, the app, the test key of `testing/FR-1083`, its file, the seed
of the lane, its class (`fail`, `flake` or `environment`), its evidence, and
the first 400 bytes of its message; and the `not_run` list of `gates/FR-019`.
A green run SHALL write a report with no failures. `--json` SHALL print one
final line `{"failure_report": PATH}`. Writing the report SHALL NOT change the
run's outcome, and a failure to write it SHALL print a warning naming the cause.

#### Scenario: the report names every failure with its seed {#gates/FR-020/S1}
- **GIVEN** a fixture run with two failing tests in two lanes under `GATEHOUSE_LOOP=1`
- **WHEN** the run ends
- **THEN** `failures.json` lists both with test key, file, signature, seed, class `fail` and the first 400 bytes of the message at most

#### Scenario: a step with no test is a failure too {#gates/FR-020/S6}
- **GIVEN** a fixture run in which a source-rule step fails on one file
- **WHEN** the run ends
- **THEN** the report lists the step with `test` and `seed` null, the file, and a signature that names the step and the first error line

#### Scenario: the machine and database are recorded {#gates/FR-020/S2}
- **GIVEN** a fixture run that used a kit database
- **WHEN** the run ends
- **THEN** the report holds the cpu and scheduler counts, the operating system, and the database's `fsync` and `max_connections`

#### Scenario: a green run leaves a report {#gates/FR-020/S3}
- **GIVEN** a run that passes
- **WHEN** it ends
- **THEN** the report has an empty failure list, so the history shows the green

#### Scenario: the last twenty are kept {#gates/FR-020/S4}
- **GIVEN** twenty-one runs
- **WHEN** the last ends
- **THEN** twenty reports remain beside `failures.json`, the oldest gone

#### Scenario: an unwritable directory warns {#gates/FR-020/S5}
- **GIVEN** `tmp/gatehouse` made read-only
- **WHEN** a run ends
- **THEN** the run's status is the one the tests gave and a warning names the directory

### Requirement: `gates/FR-021` - the seed-repeat varies the scheduler and case counts on a reference or nightly run

On a run with `GATEHOUSE_REFERENCE=1`, and on the nightly run of
`gates/FR-018`, `Gatehouse.Tests.Repeat` SHALL give its runs of one package
alternating configurations, starting with the small one: two schedulers
(`+S 2:2`) and two cases (`--max-cases 2`), then the machine's online
schedulers and `--max-cases` of twice that number. The number of runs SHALL
not change. A test whose outcome differs between runs SHALL be reported with
the configuration of the failing run, and `testing/FR-079`'s rerun of it SHALL
use that same seed and that same configuration. With neither marker set the
runs SHALL be as `testing/FR-079` has them.

#### Scenario: runs alternate configurations {#gates/FR-021/S1}
- **GIVEN** `GATEHOUSE_REFERENCE=1` and a repeat of four runs on a 16-scheduler machine
- **WHEN** the runs start
- **THEN** their schedulers are 2, 16, 2, 16 and their case counts 2, 32, 2, 32

#### Scenario: a failure names its configuration {#gates/FR-021/S2}
- **GIVEN** a fixture test that fails only with more than 4 schedulers
- **WHEN** the repeat runs it
- **THEN** the report names the test with the seed and `schedulers: 16`, and the rerun used that seed and 16 schedulers

#### Scenario: a local repeat is unchanged {#gates/FR-021/S3}
- **GIVEN** no marker set
- **WHEN** the repeat runs
- **THEN** every run uses the machine's default schedulers and case count

### Requirement: `gates/FR-022` - a failure that passes on its rerun is a flake with evidence and an owner

A failed test that passes on a rerun with the same seed and the same
configuration SHALL be class `flake` in the report of `gates/FR-020`, with the
number of reruns, the seeds and their outcomes, and SHALL write the one event
of `testing/FR-1083`. A test that fails again SHALL be class `fail`. For each
`flake` entry the report SHALL name an `owner`: the open change whose
`tasks.md` names the test's file, or else `null`. For an owner it SHALL print
the quarantine tag of `testing/FR-1084` with that owner and its expiry, and
SHALL NOT edit any file. A `flake` entry SHALL leave the step `warned`, as
`testing/FR-1006` does, and SHALL be printed as `passes alone`, never as
`flaky`.

#### Scenario: a failure that passes on its rerun {#gates/FR-022/S1}
- **GIVEN** a fixture test that fails once under seed S and passes when rerun under S
- **WHEN** the run ends
- **THEN** the report holds it as `flake` with the rerun count and S, one `testing/FR-1083` event is written, and the step is `warned`

#### Scenario: a failure that repeats is a failure {#gates/FR-022/S2}
- **GIVEN** a fixture test that fails again on every rerun under S
- **WHEN** the run ends
- **THEN** the report holds it as `fail` and the step fails

#### Scenario: an open change owns the flake {#gates/FR-022/S3}
- **GIVEN** a flake in a file that the `tasks.md` of one open change names
- **WHEN** the report is written
- **THEN** it names that change as `owner` and prints the tag, and no file is edited

#### Scenario: no owner is said plainly {#gates/FR-022/S4}
- **GIVEN** a flake in a file no open change names
- **WHEN** the report is written
- **THEN** `owner` is `null` and the report says so

#### Scenario: an archived change is not an owner {#gates/FR-022/S5}
- **GIVEN** a flake in a file that only an archived change's `tasks.md` names
- **WHEN** the report is written
- **THEN** `owner` is `null`
