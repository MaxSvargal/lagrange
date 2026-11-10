## MODIFIED Requirements

### Requirement: `deployment/FR-257` - the loop host proves a push with two heavy runs allowed

The `loop_host` play SHALL write `PREPUSH_HEAVY_RUNS` to an account's `~/.config/lagrange/prepush.env` from `lagrange_loop_heavy_runs` (default 2), and `lagrange-prepush` SHALL start its unit with `GATEHOUSE_HEAVY_RUNS` set to that value, or to 1 when the file holds none (`testing/FR-935`). The play SHALL write `PREPUSH_KEEP_GOING` from `lagrange_loop_keep_going` (default 1), and `lagrange-prepush` SHALL start its unit with `GATEHOUSE_KEEP_GOING` set to that value, or to 1 when the file holds none, so a failed lane does not hide the lanes after it (`testing/FR-1073`).

#### Scenario: the unit carries the heavy count {#deployment/FR-257/S1}
- **WHEN** the play converges a repository marked `prepush` and `lagrange-prepush` starts a unit
- **THEN** the settings hold `PREPUSH_HEAVY_RUNS=2` and the unit's `mix prepush` runs with `GATEHOUSE_HEAVY_RUNS=2`

#### Scenario: the unit keeps going after a failure {#deployment/FR-257/S2}
- **WHEN** the play converges a repository marked `prepush` and `lagrange-prepush` starts a unit
- **THEN** the settings hold `PREPUSH_KEEP_GOING=1` and the unit's `mix prepush` runs with `GATEHOUSE_KEEP_GOING=1`
