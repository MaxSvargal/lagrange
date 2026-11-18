## ADDED Requirements

### Requirement: `monitoring-console/FR-001` - the Machines page shows every source, its load and what runs on it

The console SHALL list every source the platform enrolled with its kind, owner, status (`online`, `late` or `offline`), time of its last batch and its CPU, memory and disk use over the last hour, and under each source the loops, task runs and gate runs on it now, joined by host name. A source with no batch yet SHALL be listed as `never reported`, not hidden.

#### Scenario: a busy loop host shows its work {#monitoring-console/FR-001/S1}
- **GIVEN** source `dev1` reporting every 10 s, running one loop with two task runs and one gate run
- **WHEN** an operator opens Machines
- **THEN** `dev1` reads `online` with its three load sparklines, and under it the loop, both task runs with their change and task, and the gate run with its step

#### Scenario: a known machine that never reported is listed {#monitoring-console/FR-001/S2}
- **GIVEN** host `mac-anna` enrolled by its orchestrator's connection and silent
- **WHEN** an operator opens Machines
- **THEN** `mac-anna` is listed as `never reported` with its owner

### Requirement: `monitoring-console/FR-002` - the Waiting page lists what waits on a person, oldest first

The console SHALL list every open ask and hold across the reporting loop hosts, oldest first, each with its repository, change, reason, who placed it, its age and the command that answers or lifts it. An item that waits longer than the configured threshold, 24 hours by default, SHALL be marked overdue.

#### Scenario: an old hold is first and overdue {#monitoring-console/FR-002/S1}
- **GIVEN** an ask open 2 hours and a hold open 30 hours
- **WHEN** an operator opens Waiting
- **THEN** the hold is first, marked overdue, with its lift command, and the ask follows

### Requirement: `monitoring-console/FR-003` - the Changes page shows the OpenSpec flow and what blocks each change

The console SHALL show the open changes of each repository counted by status, and per change its status, level, days in its status and the changes it depends on that are not archived. A change whose days in status pass the configured threshold, 7 by default, SHALL be marked stale.

#### Scenario: a blocked change names its blocker {#monitoring-console/FR-003/S1}
- **GIVEN** change `b` approved for 9 days and depending on draft `a`
- **WHEN** an operator opens Changes
- **THEN** `b` is marked stale and names `a` as its blocker

### Requirement: `monitoring-console/FR-004` - the Gates page shows runs, durations and failures per step

The console SHALL show for a chosen range the gate runs per host and per step, with their count, median and 95th percentile duration, failure share and cached share, from gate verdict events, and SHALL list the failed runs newest first with their change and step.

#### Scenario: a failing step stands out {#monitoring-console/FR-004/S1}
- **GIVEN** 20 `credo` runs in the last day, 5 of them failed
- **WHEN** an operator opens Gates for the last day
- **THEN** `credo` shows 20 runs and a failure share of 25 %, and its 5 failed runs are listed newest first

### Requirement: `monitoring-console/FR-005` - the Spend page shows tokens and dollars per account, change and day

The console SHALL show for a chosen range the tokens and dollars spent per account, per change and per day from turn events, each account's use against its limit when the account reports one, and the dollars and hours per archived change.

#### Scenario: an account near its limit is marked {#monitoring-console/FR-005/S1}
- **GIVEN** an account that reports 92 % of its weekly limit used
- **WHEN** an operator opens Spend
- **THEN** that account is marked near its limit with 92 %

### Requirement: `monitoring-console/FR-006` - every chart reads its range at the storage's resolution and updates live

Each chart SHALL offer the ranges 1 hour, 6 hours, 1 day, 7 days and 30 days, SHALL name the resolution it shows, and SHALL add a new point within 5 seconds of its record being kept, without reloading the page. A chart with no data SHALL say so.

#### Scenario: a new batch reaches an open chart {#monitoring-console/FR-006/S1}
- **GIVEN** an operator watching `dev1`'s CPU for the last hour
- **WHEN** `dev1` sends a batch
- **THEN** the chart shows its point within 5 seconds and still names `raw`

#### Scenario: a long range names a coarser resolution {#monitoring-console/FR-006/S2}
- **WHEN** an operator picks 30 days
- **THEN** the chart names `hour`

### Requirement: `monitoring-console/FR-007` - only an operator signs in, and the console adds no machine

The console SHALL let only a platform operator sign in and SHALL refuse every page to anyone else. It SHALL offer no way to add, enroll or revoke a source: it lists the machines the platform enrolled on its own (`observability/FR-024`).

#### Scenario: a person who is not an operator is refused {#monitoring-console/FR-007/S1}
- **WHEN** a signed-in user who is not an operator opens Machines
- **THEN** the console answers 403 and shows no source
