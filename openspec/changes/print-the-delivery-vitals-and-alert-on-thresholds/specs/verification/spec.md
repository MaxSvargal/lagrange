## ADDED Requirements

### Requirement: `verification/FR-1378` - a fixed set of delivery figures from the journal

`mix gatehouse.vitals` SHALL compute, over a window of whole days, the flow figures (approve-to-main lead time, landings per day, count and age of near-done changes), quality figures (red-main minutes, time to green), loop figures (commits per hour per repository, the share of coder turns with no edit, the park share), gate figures (minutes p50 and p95, the share not green, flakes, overload reds), host figures (load per core, heavy-run queue wait) and debt figures (entries, cost per metric, trend), from the journal, the base's first-parent history and the changes. It SHALL print them as blocks, as one line with `--line` and as JSON with `--json`. A figure whose input events are absent SHALL print `n/a` naming the missing kind.

#### Scenario: flow {#verification/FR-1378/S1}
- **GIVEN** a change approved at 10:00 whose last task landed on the base at 16:00, and an approved change with 4 of 5 tasks ticked, its newest tick 3 days old
- **WHEN** the figures of that day are computed
- **THEN** `lead_hours` is 6, `near_done` is 1 and `near_done_age_days` is 3

#### Scenario: red main {#verification/FR-1378/S2}
- **GIVEN** a red `host_verdict` of gate `prepush` on a base commit at 12:00 and a green one of the same gate at 12:45
- **WHEN** the figures of that day are computed
- **THEN** `red_main_minutes` is 45 and `time_to_green_minutes` is 45

#### Scenario: loops and gates {#verification/FR-1378/S3}
- **GIVEN** 3 converged `loop_outcome` and 1 `park` events in a 1-day window, 4 coder turns of which 1 has `edits` 0, and `gate_run` events of 60, 120 and 600 seconds with one failed
- **WHEN** the figures are computed
- **THEN** `commits_per_hour` is 0.125, `park_share` is 0.25, `no_edit_share` is 0.25, `gate_minutes` p50 is 2 and `not_green_share` is one third

#### Scenario: a missing input {#verification/FR-1378/S4}
- **GIVEN** a journal with no `host_load` event
- **WHEN** `mix gatehouse.vitals` runs
- **THEN** the host block prints `load_per_core n/a (no host_load)` and no zero for it

### Requirement: `verification/FR-1379` - four thresholds name a breach

The platform SHALL name a breach when a repository with an approved open task and a loop event in the last 7 days landed no task in the last 2 hours, when the newest load per core is over 2, when main has stood red for more than 60 minutes, and when more than 5 changes are near done. Each value SHALL be overridable in `.gatehouse.exs` `vitals: [alerts:]`. `mix gatehouse.vitals --alerts` SHALL print each breach and exit 0.

#### Scenario: a silent loop {#verification/FR-1379/S1}
- **GIVEN** an approved change with an open task, a `loop_turn` 30 minutes ago and the newest converged `loop_outcome` 3 hours ago
- **WHEN** the breaches are computed
- **THEN** one breach `silent:<repo>` is named

#### Scenario: under every threshold {#verification/FR-1379/S2}
- **GIVEN** a load per core of 1.5, a green main, 2 near-done changes and a landing 1 hour ago
- **WHEN** `mix gatehouse.vitals --alerts` runs
- **THEN** it prints `alerts: none` and exits 0

#### Scenario: an overridden threshold {#verification/FR-1379/S3}
- **GIVEN** `vitals: [alerts: [near_done_max: 1]]` and 2 near-done changes
- **WHEN** the breaches are computed
- **THEN** a `near_done` breach is named
