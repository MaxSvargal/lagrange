## ADDED Requirements

### Requirement: `monitoring-console/FR-012` - the console reads events as rows and counts a run's summary as its steps

The console SHALL read the events and event counts of every page from the event rows (`observability/FR-026`), so Delivery's 30-day and Gates' weekly windows reach past the raw batch retention. On Gates and Delivery a `gate_steps` summary SHALL count as its steps: each entry adds its count to the step's runs and outcome, its seconds to the step's wall time and gate time, and its seconds over its count, that many times, to the step's duration quantiles; its slot wait, CPU and peak memory enter as an individual row's would. Failed runs, failures one step alone caught and the wall minutes per catch SHALL read the individual `gate_step` rows, which every non-green step still is. The Metrics page SHALL list `gate_steps` as its own event kind. A figure SHALL read the same whether its steps arrived as rows or as summaries.

#### Scenario: Gates reads the same from rows and from summaries {#monitoring-console/FR-012/S1}
- **GIVEN** a day of 20 `credo` runs, 15 `ok` with 2 s each and 5 `failed`, once sent as 20 `gate_step` rows and once as 15 summary entries and 5 rows
- **WHEN** an operator opens Gates for the last day on each
- **THEN** both read 20 runs, a failure share of 25 %, the same median and 95th percentile, the same wall time, and the same 5 failed runs newest first

#### Scenario: Delivery reads a month past the raw retention {#monitoring-console/FR-012/S2}
- **GIVEN** reds and gate runs on each of the last 30 days and raw batches kept for 7
- **WHEN** an operator opens Delivery for 30 days
- **THEN** the reds per day and the compile time per day show all 30 days

#### Scenario: an estimated time does not break the page {#monitoring-console/FR-012/S3}
- **GIVEN** a `step_red` event whose `at` was unreadable and was kept at its batch's time
- **WHEN** an operator opens Gates
- **THEN** the page renders and lists that red at its batch's time

### Requirement: `monitoring-console/FR-013` - Machines shows a raised memory alarm

The Machines page SHALL mark a source whose latest `system.memory.alarm` is 1 in its tab and its list row, and SHALL shade on its memory chart the spans in the range where the alarm was raised. A source that never reported the metric SHALL show no mark and its alarm SHALL read `not collected`.

#### Scenario: a raised alarm is marked and its span shaded {#monitoring-console/FR-013/S1}
- **GIVEN** source `dev1` whose memory alarm was raised from 10:00 to 10:20 and is raised again now, and source `mac1` that never reported it
- **WHEN** an operator opens Machines for the last hour
- **THEN** `dev1`'s tab and row carry the alarm mark and its memory chart shades 10:00 to 10:20 and the current span, and `mac1` reads alarm `not collected`
