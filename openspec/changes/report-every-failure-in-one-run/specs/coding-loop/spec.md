## ADDED Requirements

### Requirement: `coding-loop/FR-220` - the loop repairs from the whole failure report and a round that shrinks it is free

`Lagrange.Loop.Gate` SHALL read the failure report of `gates/FR-020` that the
check names and SHALL add its `fail` entries and its `not_run` list to the
check. The repair task SHALL carry every `fail` entry of the report (test key,
file, seed, message and the step's fix), not only the first. A `flake` entry
SHALL NOT be given to the coder as a failure to repair; it SHALL be recorded
as the `testing/FR-1083` event the gate wrote, and when its `owner` is `null`
the loop SHALL add one task to the plan to fix or quarantine it, naming the
test key and the report. A repair round after which the set of failing test
keys is a strict subset of the set before it SHALL NOT count against the
lane's repair limit; any other round SHALL. A check whose report cannot be
read SHALL fall back to the step findings it reads today.

#### Scenario: the repair sees every failure {#coding-loop/FR-220/S1}
- **GIVEN** a check whose report lists three `fail` entries in two files
- **WHEN** the repair task is built
- **THEN** it names all three tests with their seeds and messages

#### Scenario: progress is free {#coding-loop/FR-220/S2}
- **GIVEN** a lane with a repair limit of two, whose checks fail on three tests, then two, then one
- **WHEN** each round ends
- **THEN** the lane has spent no repair and is not parked

#### Scenario: no progress spends a repair {#coding-loop/FR-220/S3}
- **GIVEN** a lane whose check fails on the same two tests after a round, and then on a third
- **WHEN** the rounds end
- **THEN** each spent a repair and the lane parks at the limit

#### Scenario: a flake is not handed to the coder {#coding-loop/FR-220/S4}
- **GIVEN** a report with one `fail` entry and one `flake` entry whose owner is `null`
- **WHEN** the repair task is built
- **THEN** it lists only the `fail` entry, and the plan gains one task naming the flake's key

#### Scenario: an unreadable report falls back {#coding-loop/FR-220/S5}
- **GIVEN** a check whose `failure_report` path does not exist
- **WHEN** the check is read
- **THEN** the findings are those of the failed steps and the round counts as before
