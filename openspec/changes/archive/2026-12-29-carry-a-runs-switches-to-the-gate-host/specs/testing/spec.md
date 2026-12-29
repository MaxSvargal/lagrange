## ADDED Requirements

### Requirement: testing/FR-1835 A remote gate run carries the caller's switches

A gate run sent to the gate host SHALL carry `--keep-going` when the caller's
environment sets `GATEHOUSE_KEEP_GOING=1`, and a step run's `--files` list, so
that the run on the host behaves as the same run would locally.

#### Scenario: keep-going reaches the host {#testing/FR-1835/S1}

- **GIVEN** `GATEHOUSE_KEEP_GOING=1` in the caller's environment
- **WHEN** `mix gatehouse.remote prepush` sends the run
- **THEN** the `lagrange-lane-gate` call holds `--keep-going`

#### Scenario: a step's files reach the host {#testing/FR-1835/S2}

- **GIVEN** `mix gatehouse.remote step:format --files lib/a.ex`
- **WHEN** the run is sent
- **THEN** the `lagrange-lane-gate` call is `step:format --files lib/a.ex`
  and the host runs the step on that file, not `--all`
