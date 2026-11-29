## ADDED Requirements

### Requirement: `coding-loop/FR-803` - a gate stopped at its wall time is judged by its stop

When a check's output carries the lane gate's line `ran over its wall time of S s; stopped`, or the check exits 124, `Gate.parse/2` SHALL end it `environment: :wall_time`, before it reads step lines, a summary line or a compile failure. Its findings SHALL be one finding `tests` with the last `Failed:` or `N failures` line printed before the stop, or `no test result before the stop` when there is none, and its tail SHALL end at that line. The runner SHALL NOT rerun a `:wall_time` check unchanged on any seat; it SHALL park the run with kind `wall_time` and an ask that names the wall in seconds, the `Finished in` time printed, the route's prediction from the log's first line and the failed count.

#### Scenario: a seat run stopped after its result {#coding-loop/FR-803/S1}
- **GIVEN** an output whose first line routes to `check-178` at `219 s`, that prints `Finished in 3424.9 seconds`, `Failed: 1 property, 65 tests`, then `ExUnit.Server` ETS errors, and ends `lane-gate: seat 1 of resher ran over its wall time of 3600 s; stopped`, with status 124
- **WHEN** it is parsed and the runner parks the run
- **THEN** the environment is `:wall_time`, the finding reads `Failed: 1 property, 65 tests`, the ask names `3600 s`, `3424.9`, `219 s` and `65`, and neither the tail nor the ask holds `ExUnit.Server`

#### Scenario: the stop line decides with another status {#coding-loop/FR-803/S2}
- **GIVEN** an output that ends with the stop line and exits 1
- **WHEN** it is parsed
- **THEN** the environment is `:wall_time`

#### Scenario: a stop with no test result {#coding-loop/FR-803/S3}
- **GIVEN** an output that exits 124 and printed no test result line
- **WHEN** it is parsed
- **THEN** the environment is `:wall_time` and the finding reads `no test result before the stop`

#### Scenario: no rerun of a stopped seat run {#coding-loop/FR-803/S4}
- **GIVEN** a seat check that prints a seat start line and the stop line
- **WHEN** the runner judges the turn
- **THEN** it runs no second check and the run parks with kind `wall_time`
