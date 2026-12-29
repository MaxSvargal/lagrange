## ADDED Requirements

### Requirement: `coding-loop/FR-1925` - every gate run carries its class and cause, and the loop reports gate time by class

The runner SHALL record on each `gate_run` event a `class`, one of `green`, `defect`, `lint`, `flaky` and `harness`, and a `cause`, a token from a closed list, derived from the gate's exit, step results and log by ordered rules where the first matching rule wins. A run whose gate exited 0 SHALL be `green` whatever its first check reported. A red whose failed tests half or more timed out SHALL be `harness` with cause `load-timeouts`. A red whose only failed steps run no tests SHALL be `lint` with the step named as its cause. A red whose failed tests all failed in gate runs of other changes in the window SHALL be `flaky` with the tests named. `mix lagrange.loop metrics --gate-time [--days N] [--json]` SHALL print, read-only, per day the hours of each class and cause, the hours of runs on the tree and base that the change's previous run of the same gate already judged, and the 20 failing tests seen in the most distinct changes with their run and timeout counts.

#### Scenario: a gate that passed on its overload rerun is green {#coding-loop/FR-1925/S1}
- **GIVEN** a fixture gate result with exit 0 whose first check failed the step `precommit` over the load ceiling and whose log reads "passed on check-178"
- **WHEN** the runner records the `gate_run` event
- **THEN** the event's `class` is `green`, where `outcome` alone reads `red_agent` on the base

#### Scenario: failed tests that timed out at load are a harness red {#coding-loop/FR-1925/S2}
- **GIVEN** a fixture gate log whose two failed tests each show `ExUnit.TimeoutError` and whose step line reads "failed at load 73.3 over ceiling 24"
- **WHEN** the runner records the `gate_run` event
- **THEN** the event's `class` is `harness` and its `cause` is `load-timeouts`

#### Scenario: a test failing in three changes is flaky, one failing in one change is a defect {#coding-loop/FR-1925/S3}
- **GIVEN** fixture events of three changes whose gate logs all fail the fixture test `t_test.exs:7`, and a fourth change whose two gate runs both fail only `u_test.exs:9`
- **WHEN** `mix lagrange.loop metrics --gate-time --json` reads them
- **THEN** the three runs are `flaky` naming `t_test.exs:7`, and both runs of the fourth change are `defect`

#### Scenario: the report sums hours per day, class and repeat {#coding-loop/FR-1925/S4}
- **GIVEN** fixture events on two days: a green run of 600 s, a lint red of 300 s, and a second run of 900 s on the same tree and base as the lint red, then a run of 400 s on that tree over a new base
- **WHEN** `mix lagrange.loop metrics --gate-time --json` runs
- **THEN** it prints each day's hours by class, 0.25 repeat hours, and writes nothing to the database

### Requirement: `coding-loop/FR-1926` - a harness red goes back to a seat, not to the coder

When a task's gate run has class `harness`, the runner SHALL start no coder turn for it. It SHALL run the same tree once more on a seat where the cause can have cleared (a seat under its load ceiling for `load-timeouts` and `admission`, a database with free connections for `db`, a ready build for `cold-build`), and SHALL go on as the rerun's class says. On a second `harness` red for the same tree, the runner SHALL park the task as `harness:<cause>` and raise one alert to the orchestrator naming the cause and both logs. A red of class `lint`, `defect` or `flaky` SHALL go to the coder as before.

#### Scenario: a load-timeout red reruns once and goes on {#coding-loop/FR-1926/S1}
- **GIVEN** a fixture loop whose task's first gate run is `harness` with cause `load-timeouts` and whose rerun on a fixture seat under its ceiling is green
- **WHEN** the runner handles the first gate run
- **THEN** no coder turn starts, the rerun runs on the same tree, and the task goes on green

#### Scenario: a second harness red parks with its cause {#coding-loop/FR-1926/S2}
- **GIVEN** a fixture loop whose task's gate run and its rerun are both `harness` with cause `db`
- **WHEN** the runner handles the rerun
- **THEN** the task parks as `harness:db`, one alert names the cause and both logs, and no coder turn starts

#### Scenario: a lint red still goes to the coder {#coding-loop/FR-1926/S3}
- **GIVEN** a fixture loop whose task's gate run is `lint` with cause `source_rules`
- **WHEN** the runner handles it
- **THEN** a coder turn starts with the findings, as on the base
