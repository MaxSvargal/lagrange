## ADDED Requirements

### Requirement: `deployment/FR-567` - a lane-gate seat report answers from the built gatehouse beams without a project compile

`lagrange-lane-gate REPO heavy seat [--json]` SHALL, when `<LANE_GATE_CLONE>/_build/test/lib/gatehouse/ebin` exists, run `elixir -pa` on that directory from the clone, with the row's environment, and print `Gatehouse.HeavyRun.Seat.report/0` as JSON or `Gatehouse.HeavyRun.Seat.text/1` as `mix gatehouse.heavy seat` does. It SHALL run no `mix` command then. Without that directory, and for every other `heavy` verb and for `--install`, it SHALL take the `mix` path of `deployment/FR-457`.

#### Scenario: a built clone answers without mix {#deployment/FR-567/S1}
- **GIVEN** a first lane-gate clone whose `_build/test/lib/gatehouse/ebin` exists and a `mix` that fails
- **WHEN** `lagrange-lane-gate demo heavy seat --json` runs
- **THEN** it exits 0 with the report, and the log holds no `mix` call

#### Scenario: an unbuilt clone takes the mix path {#deployment/FR-567/S2}
- **GIVEN** a clone with no gatehouse ebin directory
- **WHEN** `lagrange-lane-gate demo heavy seat --json` runs
- **THEN** the log holds `mix gatehouse.heavy seat --json`, and `heavy status` takes the `mix` path in a built clone too

### Requirement: `deployment/FR-568` - the converge creates the recorded-pass stores

Each `loop_host` task that creates `<lagrange_loop_mirror_root>/<repo>.passes` SHALL also create `passes`, `skipped`, `failed`, `durations`, `steady` and `steps` inside it, owned by `lagrange_loop_mirror_owner`, group `lagrange_loop_group`, mode 2775, and change nothing on a second converge.

#### Scenario: the stores exist after a converge {#deployment/FR-568/S1}
- **GIVEN** a repository with a lane-gate row, and a `<repo>.passes` directory without the stores
- **WHEN** the loop host converges, twice
- **THEN** the six directories exist with mode 2775 and the second converge changes nothing
