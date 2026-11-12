## ADDED Requirements

### Requirement: `coding-loop/FR-321` - the turn limit follows memory and counts the whole host

When no turn limit is set, the default limit SHALL be the smaller of the
online cores and the host's total memory divided by `run_memory` of the host
profile (default 2 GB). The runs in flight SHALL be counted over every loop
unit of the owner on the host, so two watches share one limit.

#### Scenario: memory binds {#coding-loop/FR-321/S1}
- **GIVEN** 16 cores, 32 GB and `run_memory` 4 GB with no limit set
- **WHEN** the default limit is read
- **THEN** it is 8

#### Scenario: two watches share the limit {#coding-loop/FR-321/S2}
- **GIVEN** a limit of 4 and 3 live run units of another watch's repository
- **WHEN** this watch ticks with room for many starts
- **THEN** it starts one run

### Requirement: `coding-loop/FR-322` - a killed unit is recorded

When a watch finds its own unit or a run unit ended by the OOM killer, it
SHALL record an `oom_killed` event and keep one open inbox item for the
orchestrator naming the unit. `Status.health_metrics/3` SHALL count these
events per day, and a day with one SHALL NOT read `unattended`.

#### Scenario: a kill shows in the metrics {#coding-loop/FR-322/S1}
- **GIVEN** a unit whose result is `oom-kill`
- **WHEN** the watch ticks and `metrics --days 1` runs
- **THEN** one open inbox item names the unit and the day counts 1 `oom_killed` and is not `unattended`
