## ADDED Requirements

### Requirement: `testing/FR-1294` - a gatehouse test that races the gate waits on its state, not on a window

A gatehouse test that asserts on work done by another process SHALL wait on
the state it proves (a message, an event, a count) and SHALL bound the wait by
a ceiling that only ends a hung run. A fixed window shorter than the work can
take under the host's load SHALL NOT decide the test. A check that something
did not happen SHALL be a quiescence check after the positive state.

#### Scenario: the gate hands the next step on under load {#testing/FR-1294/S1}
- **GIVEN** `packages/gatehouse/test/gatehouse/gates_beside_test.exs` S1 and busy-loop processes at three times the core count
- **WHEN** the test runs 20 times with its seed
- **THEN** it passes every run, and `package_repeat` still starts only after `affected` ends

#### Scenario: the red is published before the later step ends {#testing/FR-1294/S2}
- **GIVEN** `first_red_test.exs` `testing/FR-1238/S1` and an event write delayed by 3 seconds
- **WHEN** the test runs
- **THEN** it passes, and the event is read while the later step still runs

#### Scenario: freed cores start the queued lanes {#testing/FR-1294/S3}
- **GIVEN** `live_admission_test.exs` `testing/FR-1242/S1` and the pool's recheck delayed by 1 second
- **WHEN** the test runs
- **THEN** it passes, and exactly five lanes start and a sixth does not
