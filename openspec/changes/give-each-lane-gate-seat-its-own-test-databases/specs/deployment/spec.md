## ADDED Requirements

### Requirement: `deployment/FR-540` - each lane-gate seat gets its own values for the row's seat variables

When the repository row of a lane gate names `seat_env`, `lagrange-lane-gate REPO` SHALL set each named variable to `_s<N>` in the unit of seat N, after the row's static `env`, and SHALL set `LANE_GATE_SEAT` to N in every seat unit. A row without `seat_env` SHALL get no other variable.

#### Scenario: two seats get two values {#deployment/FR-540/S1}
- **GIVEN** a lane-gate row with `seat_env: [PARTITION_BASE]` and two seats
- **WHEN** two runs hold seat 1 and seat 2 at once
- **THEN** the gate of seat 1 sees `PARTITION_BASE=_s1` and `LANE_GATE_SEAT=1`, and the gate of seat 2 sees `PARTITION_BASE=_s2` and `LANE_GATE_SEAT=2`

#### Scenario: the seat value wins over a static entry {#deployment/FR-540/S2}
- **GIVEN** a row whose `env` sets `PARTITION_BASE=_x` and whose `seat_env` names `PARTITION_BASE`
- **WHEN** a run holds seat 3
- **THEN** the gate sees `PARTITION_BASE=_s3`

#### Scenario: a row without seat_env {#deployment/FR-540/S3}
- **GIVEN** a lane-gate row without `seat_env`
- **WHEN** a run holds seat 2
- **THEN** the gate sees `LANE_GATE_SEAT=2` and no `PARTITION_BASE`
