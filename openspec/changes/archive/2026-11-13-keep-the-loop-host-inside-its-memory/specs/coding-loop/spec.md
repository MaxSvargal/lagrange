## ADDED Requirements

### Requirement: `coding-loop/FR-321` - the turn limit follows memory and counts the whole host

When no turn limit is set, the default limit SHALL be the smaller of the
online cores and the memory runs may hold divided by `run_memory` of the host
profile (default 2 GB), and at least 1. The memory runs may hold SHALL be the
`MemoryMax` of `lagrange-runs.slice` when the user manager gives one in bytes,
else the host's total memory. The runs in flight SHALL be counted over every
loop run unit of the owner on the host, so two watches share one limit.

#### Scenario: memory binds {#coding-loop/FR-321/S1}
- **GIVEN** 16 cores, 32 GB and `run_memory` 4 GB with no limit set
- **WHEN** the default limit is read
- **THEN** it is 8

#### Scenario: two watches share the limit {#coding-loop/FR-321/S2}
- **GIVEN** a limit of 4 and 3 live run units of another watch's repository
- **WHEN** this watch ticks with room for many starts
- **THEN** it starts one run

#### Scenario: the run slice binds {#coding-loop/FR-321/S3}
- **GIVEN** 16 cores, 32 GB, a `lagrange-runs.slice` `MemoryMax` of 14 GB and the default `run_memory`, with no limit set
- **WHEN** the default limit is read
- **THEN** it is 7

### Requirement: `coding-loop/FR-322` - a killed unit is recorded

When a watch finds its own unit or a run unit ended by the OOM killer, it
SHALL record one `oom_killed` event per kill and keep one open inbox item for
the orchestrator naming the unit. `Status.health_metrics/3` SHALL count these
events per day, and a day with one SHALL NOT read `unattended`.

#### Scenario: a kill shows in the metrics {#coding-loop/FR-322/S1}
- **GIVEN** a run unit whose result is `oom-kill`
- **WHEN** the watch ticks and `metrics --days 1` runs
- **THEN** one open inbox item names the unit and the day counts 1 `oom_killed` and is not `unattended`

#### Scenario: the watch's own kill is recorded once {#coding-loop/FR-322/S2}
- **GIVEN** the journal of the watch's own unit records that it failed with result `oom-kill`
- **WHEN** the restarted watch ticks twice
- **THEN** there is one `oom_killed` event and one open inbox item naming the watch's unit
