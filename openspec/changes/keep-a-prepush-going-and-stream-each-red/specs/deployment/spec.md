## MODIFIED Requirements

### Requirement: `deployment/FR-257` - the loop host proves a push with two heavy runs allowed

The `loop_host` play SHALL write `PREPUSH_HEAVY_RUNS` to an account's `~/.config/lagrange/prepush.env` from `lagrange_loop_heavy_runs` (default 2), and `lagrange-prepush` SHALL start its unit with `GATEHOUSE_HEAVY_RUNS` set to that value, or to 1 when the file holds none (`testing/FR-935`). The play SHALL write `PREPUSH_KEEP_GOING` from `lagrange_loop_keep_going` (default 1), and `lagrange-prepush` SHALL start its unit with `GATEHOUSE_KEEP_GOING` set to that value, or to 1 when the file holds none, so a red does not hide the steps and lanes after it (`testing/FR-1832`); 0 stops the proof at its first red. A run started with `--keep-going`, or with `--nightly`, SHALL start its unit with `GATEHOUSE_KEEP_GOING=1`, and a queued run SHALL keep that option until its unit starts.

#### Scenario: the unit carries the heavy count {#deployment/FR-257/S1}
- **WHEN** the play converges a repository marked `prepush` and `lagrange-prepush` starts a unit
- **THEN** the settings hold `PREPUSH_HEAVY_RUNS=2` and the unit's `mix prepush` runs with `GATEHOUSE_HEAVY_RUNS=2`

#### Scenario: the unit keeps going after a failure {#deployment/FR-257/S2}
- **GIVEN** a repository marked `prepush` whose settings hold `PREPUSH_KEEP_GOING=0`, and a heavy-run queue set
- **WHEN** `lagrange-prepush --keep-going` starts a run that is queued, and later a plain `lagrange-prepush` starts another run
- **THEN** the first run's unit, once admitted, runs with `GATEHOUSE_KEEP_GOING=1`, and the second run's unit runs with `GATEHOUSE_KEEP_GOING=0`

#### Scenario: the unit keeps going by default {#deployment/FR-257/S3}
- **WHEN** the play converges a repository marked `prepush` and `lagrange-prepush` starts a unit, and again on a settings file without `PREPUSH_KEEP_GOING`
- **THEN** the settings hold `PREPUSH_KEEP_GOING=1` and the unit's `mix prepush` runs with `GATEHOUSE_KEEP_GOING=1` both times

#### Scenario: a nightly run keeps going {#deployment/FR-257/S4}
- **GIVEN** settings that hold `PREPUSH_KEEP_GOING=0`
- **WHEN** `lagrange-prepush` starts a run with `--nightly`
- **THEN** its unit runs `mix prepush` and `mix test.tiers` with `GATEHOUSE_KEEP_GOING=1`
