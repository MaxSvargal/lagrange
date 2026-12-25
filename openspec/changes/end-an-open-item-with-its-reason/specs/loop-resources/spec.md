## MODIFIED Requirements

### Requirement: `coding-loop/FR-322` - a killed unit is recorded

When a watch finds its own unit or a run unit ended by the OOM killer, it
SHALL record one `oom_killed` event per kill and keep one open inbox item for
the orchestrator per slice for the kills at most two minutes apart, naming the
slice, the peak and the limit of its memory, and the units.
`Status.health_metrics/3` SHALL count these events per day, and a day with one
SHALL NOT read `unattended`.

#### Scenario: a kill shows in the metrics {#coding-loop/FR-322/S1}
- **GIVEN** a run unit whose result is `oom-kill`
- **WHEN** the watch ticks and `metrics --days 1` runs
- **THEN** one open inbox item names the unit and the day counts 1 `oom_killed` and is not `unattended`

#### Scenario: the watch's own kill is recorded once {#coding-loop/FR-322/S2}
- **GIVEN** the journal of the watch's own unit records that it failed with result `oom-kill`
- **WHEN** the restarted watch ticks twice
- **THEN** there is one `oom_killed` event and one open inbox item naming the watch's unit

#### Scenario: the kills of one overrun are one item {#coding-loop/FR-322/S3}
- **GIVEN** two run units of one slice that the OOM killer ended within two minutes
- **WHEN** the watch ticks
- **THEN** there are two `oom_killed` events and one open item naming the slice, its peak, its limit and both units
