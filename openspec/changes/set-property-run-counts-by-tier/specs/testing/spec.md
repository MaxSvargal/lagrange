## ADDED Requirements

### Requirement: `testing/FR-1474` - a DB-backed property check takes its run count from the gate tier

The test kit SHALL give a property check that touches the database a run count chosen by the tier of the running gate: small in precommit, default in prepush and large in the nightly run.

#### Scenario: precommit runs fewer cases than nightly {#testing/FR-1474/S1}
- **GIVEN** a DB-backed property check that uses the helper
- **WHEN** it runs in precommit and in the nightly tier
- **THEN** the nightly run count is larger than the precommit run count

### Requirement: `testing/FR-1475` - the deadline of such a check is stated in work done

The deadline of a DB-backed property check SHALL be stated in work done and converted to time by the measured host speed, so a loaded host does not fail it by wall time alone.

#### Scenario: a slow host does not time out a bounded check {#testing/FR-1475/S1}
- **GIVEN** a host measured at half the reference speed
- **WHEN** a DB-backed property check runs within its work budget
- **THEN** it is not failed for exceeding a wall-time deadline
