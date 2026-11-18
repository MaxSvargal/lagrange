## ADDED Requirements

### Requirement: `monitoring-console/FR-001` - the Machines page groups the work by machine and by who runs it

The console SHALL list every source the platform enrolled with its kind, owner, status (`online`, `late` or `offline`), time of its last batch and its CPU, memory and disk use over the last hour. Under each source it SHALL group the work by actor: each coding loop by repository, each orchestrator session, the heavy-run seat and the deployer. Under each actor it SHALL show the task runs, gate runs, subagents and deploys running now, each with its start and expected end, and the actor's running count against its slots. A source with no batch yet SHALL be listed as `never reported`, not hidden. The page SHALL offer every machine at once or one machine with its own work timeline and load charts.

#### Scenario: a busy loop host shows its work by loop {#monitoring-console/FR-001/S1}
- **GIVEN** source `dev1` reporting every 10 s, running the loops of repositories `lagrange` with two task runs and one gate run and `resher` with one task run
- **WHEN** an operator opens Machines
- **THEN** `dev1` reads `online` with its load sparklines, and under it two loop groups: `lagrange` with 3 of its slots used, both task runs and the gate run with its step, and `resher` with its task run

#### Scenario: a known machine that never reported is listed {#monitoring-console/FR-001/S2}
- **GIVEN** host `mac-anna` enrolled by its orchestrator's connection and silent
- **WHEN** an operator opens Machines
- **THEN** `mac-anna` is listed as `never reported` with its owner

#### Scenario: an orchestrator and a loop on one machine are two groups {#monitoring-console/FR-001/S3}
- **GIVEN** a developer Mac running an orchestrator session with one subagent and a local `lagrange` loop with one task run
- **WHEN** an operator opens Machines
- **THEN** the Mac shows an orchestrator group holding the subagent and a loop group holding the task run, each with its expected end

### Requirement: `monitoring-console/FR-002` - the Waiting page splits what waits by who can answer it

The console SHALL show the number of open asks, holds and items across the reporting loop hosts, the number per kind, and how many only a person can answer and how many an orchestrator may answer, read from each item's addressee. Above the list it SHALL chart the open count per kind over time and the age by who can answer. The list SHALL be oldest first, filtered by who and by kind, in pages of at most 25, each row with its repository, change, reason, who placed it, its age and the command that answers or lifts it. An item that waits longer than the configured threshold, 24 hours by default, SHALL be marked overdue.

#### Scenario: an old hold is first and overdue {#monitoring-console/FR-002/S1}
- **GIVEN** an ask open 2 hours and a hold open 30 hours
- **WHEN** an operator opens Waiting
- **THEN** the hold is first, marked overdue, with its lift command, and the ask follows

#### Scenario: a change request waits on a person, a plan approval does not {#monitoring-console/FR-002/S2}
- **GIVEN** 30 open items: 4 change requests addressed to the person and 26 plan approvals addressed to the orchestrator
- **WHEN** an operator opens Waiting
- **THEN** it reads 30 open, 4 person only and 26 orchestrator can, and the list shows 25 rows on its first page and 5 on its second

### Requirement: `monitoring-console/FR-003` - the Changes page shows every change on a roadmap of its dependencies

The console SHALL show the changes of each repository counted by status, the tasks ticked of their total, and per change its status, level, who approved it, its tasks ticked of total, its estimated tokens, days in its status and the changes it depends on that are not archived. It SHALL draw the changes as a tree by `depends_on`, each change in the column after its last dependency, marked done, running, ready (every dependency done) or waiting (a dependency not done). A change whose days in status pass the configured threshold, 7 by default, SHALL be marked stale.

#### Scenario: a blocked change names its blocker {#monitoring-console/FR-003/S1}
- **GIVEN** change `b` approved for 9 days and depending on draft `a`
- **WHEN** an operator opens Changes
- **THEN** `b` is marked stale and waiting, names `a` as its blocker, and stands in the column after `a`

#### Scenario: a change whose dependencies are done is ready {#monitoring-console/FR-003/S2}
- **GIVEN** change `c` approved with 0 of 5 tasks ticked, depending on archived `a`
- **WHEN** an operator opens Changes
- **THEN** `c` is marked ready with 0 of 5 tasks and the person or orchestrator that approved it

### Requirement: `monitoring-console/FR-004` - the Gates page shows what each step costs and what it catches

The console SHALL show for a chosen range, per host and per step, the run count, outcomes (passed, failed, cached, unaffected), median and 95th percentile duration, wall time and its share of all gate time, the CPU seconds and peak memory once a run records them, and the failures it alone caught with the wall minutes spent per such catch. It SHALL show the wall time saved by cached and unaffected steps, and SHALL list the failed runs newest first with their change and step. A figure no run recorded SHALL read `not collected`, not zero.

#### Scenario: a failing step stands out {#monitoring-console/FR-004/S1}
- **GIVEN** 20 `credo` runs in the last day, 5 of them failed
- **WHEN** an operator opens Gates for the last day
- **THEN** `credo` shows 20 runs and a failure share of 25 %, and its 5 failed runs are listed newest first

#### Scenario: a step's share of gate time and its cost per catch {#monitoring-console/FR-004/S2}
- **GIVEN** in one day `package_tests` ran 300 wall minutes of 900 minutes of all steps and alone caught 6 failures, and its runs record no CPU seconds
- **WHEN** an operator opens Gates for the last day
- **THEN** `package_tests` shows a 33 % share of gate time, 50 minutes per catch, and its CPU reads `not collected`

### Requirement: `monitoring-console/FR-005` - the Spend page shows tokens and dollars per account, change and day

The console SHALL show for a chosen range the tokens and dollars spent per account, per change and per day from turn events, each account's use against its limit when the account reports one, and the dollars and hours per archived change.

#### Scenario: an account near its limit is marked {#monitoring-console/FR-005/S1}
- **GIVEN** an account that reports 92 % of its weekly limit used
- **WHEN** an operator opens Spend
- **THEN** that account is marked near its limit with 92 %

### Requirement: `monitoring-console/FR-006` - every chart reads its range at the storage's resolution and updates live

Each chart SHALL offer the ranges 1 hour, 6 hours, 1 day, 7 days and 30 days, SHALL name the resolution it shows, and SHALL add a new point within 5 seconds of its record being kept, without reloading the page. A chart whose data fits more than one form SHALL let the operator switch between them, keeping its range. A chart with no data SHALL say so.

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

### Requirement: `monitoring-console/FR-008` - the Overview shows what runs now, when it ends, and what lands and deploys

The Overview SHALL show the task runs, gate runs and subagents running now per actor, a timeline per actor of the work of the last hours with each running item's expected end, the running count per actor over time beside the load per machine, each repository's land queue with the step its lander is on and that step's expected end, the last deploy per target with its result, and the Waiting split of `monitoring-console/FR-002`. An expected end SHALL be the start plus the median of the last 5 green runs of the same kind on that machine, and an item with no such runs SHALL show no expected end rather than a guess.

#### Scenario: a running prepush shows when main moves {#monitoring-console/FR-008/S1}
- **GIVEN** repository `lagrange` with entry `land/1118c` at its lander's prepush step, started 10 minutes ago, whose last 5 green prepush runs on that host took a median of 31 minutes, and two entries queued behind it
- **WHEN** an operator opens the Overview
- **THEN** the land queue of `lagrange` shows `land/1118c` at prepush, its expected end in 21 minutes, and 2 queued

#### Scenario: a kind with no history shows no expected end {#monitoring-console/FR-008/S2}
- **GIVEN** a task run of a kind with no green run on its machine yet
- **WHEN** an operator opens the Overview
- **THEN** the task run is on the timeline with its start and no expected end

### Requirement: `monitoring-console/FR-009` - the Metrics page lists every figure the platform records and when it last did

The console SHALL list each figure the platform knows how to record, grouped by area (machines, work, checks, landing, deploy, waiting, spend, OpenSpec, platform), with its source, the time of its last record and the number of records in the chosen range. A figure with no record in the range SHALL be marked `not collected`, and every chart or column that shows such a figure SHALL mark it the same way.

#### Scenario: a figure no source records is marked {#monitoring-console/FR-009/S1}
- **GIVEN** no source has sent a disk metric in the last day
- **WHEN** an operator opens Metrics for the last day
- **THEN** disk use is listed as `not collected` and the Machines page marks its disk column `not collected`
