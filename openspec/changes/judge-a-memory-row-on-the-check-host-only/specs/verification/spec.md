## ADDED Requirements

### Requirement: `verification/FR-1587` - a memory row is judged on the host kind that measured it

A memory baseline row SHALL record the host kind (`check` or `loop`) it was measured on. A step's peak SHALL be judged against a row only when the run's host kind equals the row's kind. On another kind the peak SHALL be recorded and reported as informational and SHALL NOT fail the step.

#### Scenario: a peak on the other host kind does not fail {#verification/FR-1587/S1}
- **GIVEN** a `check` row of 56 MB for a step and a loop-host run that peaks at 163 MB
- **WHEN** the memory ratchet judges the run
- **THEN** no step fails and the peak is printed as informational

#### Scenario: a peak on the same host kind still fails {#verification/FR-1587/S2}
- **GIVEN** a `check` row of 56 MB and a check-host run that peaks at 300 MB
- **WHEN** the memory ratchet judges the run
- **THEN** the step fails with the baseline in the message
