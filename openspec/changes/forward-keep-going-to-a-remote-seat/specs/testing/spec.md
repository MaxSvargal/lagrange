## ADDED Requirements

### Requirement: `testing/FR-1752` - a remote gate keeps going when asked

With `GATEHOUSE_KEEP_GOING=1` in its environment, `mix gatehouse.remote GATE` SHALL send `--keep-going` with the gate to the seat, attached, with `--detach` and with `--wait`, and `lagrange-lane-gate` SHALL run that gate with `GATEHOUSE_KEEP_GOING=1`. Without the variable, neither SHALL change the run.

#### Scenario: the flag reaches the seat {#testing/FR-1752/S1}

- **GIVEN** `GATEHOUSE_KEEP_GOING=1` and a seat reached through a fake `ssh` that records its arguments
- **WHEN** `mix gatehouse.remote prepush` runs attached, then with `--detach`, then with `--wait`
- **THEN** each recorded `lagrange-lane-gate` call carries `--keep-going` after the gate

#### Scenario: the seat runs the gate with keep-going {#testing/FR-1752/S2}

- **GIVEN** `lagrange-lane-gate REPO prepush --keep-going` with a stub gate command that prints its environment
- **WHEN** the run starts
- **THEN** the stub prints `GATEHOUSE_KEEP_GOING=1`

#### Scenario: nothing changes without the variable {#testing/FR-1752/S3}

- **GIVEN** `GATEHOUSE_KEEP_GOING` unset
- **WHEN** `mix gatehouse.remote prepush` runs
- **THEN** no recorded call carries `--keep-going`
