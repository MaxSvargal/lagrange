## ADDED Requirements

### Requirement: `deployment/FR-2027` - a landing's light gate starts on its own idle floor

`lagrange-lane-gate REPO GATE --class land` SHALL start a light gate (a precommit, a precommit step, a files gate or a mix
gate) while the host's idle cores, the cores less the one-minute load, are at or over `LANE_GATE_LAND_FLOOR`, default 2,
instead of `LANE_GATE_FLOOR` (`deployment/FR-370`). A `LANE_GATE_LAND_FLOOR` above `LANE_GATE_FLOOR` SHALL count as
`LANE_GATE_FLOOR`. Every other light gate SHALL keep `LANE_GATE_FLOOR`, and a heavy gate of any class SHALL keep its load
ceiling and the seat heavy gates leave to light runs (`deployment/FR-527`). A refusal for the idle cores SHALL name the
setting whose floor refused. `seats --class land` SHALL count free seats against the landing floor; `seats` alone SHALL
keep `LANE_GATE_FLOOR`.

#### Scenario: a landing's light gate runs on a busy host {#deployment/FR-2027/S1}
- **GIVEN** 16 cores, a one-minute load of 13, `LANE_GATE_FLOOR=4` and `LANE_GATE_LAND_FLOOR=2`
- **WHEN** a precommit arrives with `--class land`, and again without a class
- **THEN** the landing's precommit runs in a seat, the other exits 75 naming 3 idle cores and `LANE_GATE_FLOOR` of 4,
  and `seats --class land` counts the free seats while `seats` counts none

#### Scenario: a landing's heavy gate keeps its ceiling {#deployment/FR-2027/S2}
- **GIVEN** a five-minute load at the ceiling of 16 cores
- **WHEN** a prepush arrives with `--class land`
- **THEN** it exits 75 naming the load and the ceiling and starts nothing

#### Scenario: the landing floor never exceeds the floor {#deployment/FR-2027/S3}
- **GIVEN** 16 cores, a one-minute load of 11, `LANE_GATE_FLOOR=4` and `LANE_GATE_LAND_FLOOR=8`
- **WHEN** a precommit arrives with `--class land`
- **THEN** it runs in a seat on 5 idle cores, as under a landing floor of 4

### Requirement: `deployment/FR-2030` - the mix of a loop host asks the class its caller names

The mix of a loop host (`deployment/FR-1676`) SHALL send each run to `lagrange-lane-gate REPO mix:SPEC` with
`--class` set to `LAGRANGE_MIX_CLASS` when it is `main`, `land` or `lane`, and `lane` when it is unset. Another value
SHALL send the run as `lane` and say so once on stderr. `LAGRANGE_MIX_URGENT=1` with the class `land` SHALL add
`--urgent`; with another class it SHALL add nothing.

#### Scenario: a run goes as lane unless its caller names a class {#deployment/FR-2030/S1}
- **GIVEN** a loop host checkout with a check host set
- **WHEN** `mix test` runs with no `LAGRANGE_MIX_CLASS`, then with `LAGRANGE_MIX_CLASS=land LAGRANGE_MIX_URGENT=1`, then with `LAGRANGE_MIX_CLASS=main LAGRANGE_MIX_URGENT=1`
- **THEN** the lane gate is asked `--class=lane`, then `--class=land --urgent`, then `--class=main` with no `--urgent`

### Requirement: `deployment/FR-2031` - the mix of a loop host runs its installs here

The mix of a loop host SHALL run `mix local.hex`, `mix local.rebar`, `mix archive` and every `mix archive.*` task here,
with the real mix, at once, as it runs `mix help`: they install into the account that runs them and compile nothing,
so they never wait for a seat.

#### Scenario: an install never waits for a seat {#deployment/FR-2031/S1}
- **GIVEN** a loop host checkout with a check host set
- **WHEN** `mix local.hex --force`, `mix local.rebar --force` and `mix archive.install x` run
- **THEN** each runs with the real mix here and none reaches the check host
