## ADDED Requirements

### Requirement: `deployment/FR-2022` - a landing's light gate starts on its own idle floor

`lagrange-lane-gate REPO GATE --class land` SHALL start a light gate (a precommit, a precommit step, a files gate or a mix
gate) while the host's idle cores, the cores less the one-minute load, are at or over `LANE_GATE_LAND_FLOOR`, default 2,
instead of `LANE_GATE_FLOOR` (`deployment/FR-370`). A `LANE_GATE_LAND_FLOOR` above `LANE_GATE_FLOOR` SHALL count as
`LANE_GATE_FLOOR`. Every other light gate SHALL keep `LANE_GATE_FLOOR`, and a heavy gate of any class SHALL keep its load
ceiling and the seat heavy gates leave to light runs (`deployment/FR-527`). A refusal for the idle cores SHALL name the
setting whose floor refused. `seats --class land` SHALL count free seats against the landing floor; `seats` alone SHALL
keep `LANE_GATE_FLOOR`.

#### Scenario: a landing's light gate runs on a busy host {#deployment/FR-2022/S1}
- **GIVEN** 16 cores, a one-minute load of 13, `LANE_GATE_FLOOR=4` and `LANE_GATE_LAND_FLOOR=2`
- **WHEN** a precommit arrives with `--class land`, and again without a class
- **THEN** the landing's precommit runs in a seat, the other exits 75 naming 3 idle cores and `LANE_GATE_FLOOR` of 4,
  and `seats --class land` counts the free seats while `seats` counts none

#### Scenario: a landing's heavy gate keeps its ceiling {#deployment/FR-2022/S2}
- **GIVEN** a five-minute load at the ceiling of 16 cores
- **WHEN** a prepush arrives with `--class land`
- **THEN** it exits 75 naming the load and the ceiling and starts nothing

#### Scenario: the landing floor never exceeds the floor {#deployment/FR-2022/S3}
- **GIVEN** 16 cores, a one-minute load of 11, `LANE_GATE_FLOOR=4` and `LANE_GATE_LAND_FLOOR=8`
- **WHEN** a precommit arrives with `--class land`
- **THEN** it runs in a seat on 5 idle cores, as under a landing floor of 4
