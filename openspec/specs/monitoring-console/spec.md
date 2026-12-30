# monitoring-console Specification

## Purpose
TBD - created by archiving change record-the-delivery-figures-the-console-reads. Update Purpose after archive.

## Requirements

### Requirement: `monitoring-console/FR-011` - the Delivery page shows how work flows from approval to main

The console SHALL show a Delivery page with: the lead time from approval to landing, median and 90th percentile, and the tasks landed per day; the first-pass rate; the reds per day by cause (`verification/FR-1351`) with the share of false reds; the returns from the train per change; the tokens per landed task by model per day; the questions per change with their median answer time; the SCRs and the tasks rewritten after start per change; and the lane setup and compile time per day. It SHALL list the changes with a landed task in the range, each with its lead time, tasks, first-pass rate, returns, real and false reds, questions, answer time, SCRs, rewritten tasks and tokens per landed task. A figure with no events SHALL read `not collected`, not 0.

#### Scenario: false reds are shown apart {#monitoring-console/FR-011/S1}
- **GIVEN** a week with 6 `defect`, 3 `flaky` and 1 `overload` reds
- **WHEN** an operator opens Delivery
- **THEN** the reds chart shows the three causes and the page reads real reds 60 % and false reds 40 %

#### Scenario: a figure with no events is not zero {#monitoring-console/FR-011/S2}
- **GIVEN** no `lane_setup` event in the range
- **WHEN** an operator opens Delivery
- **THEN** the lane setup figure reads `not collected` and the compile time still shows from `gate_step` events

### Requirement: `monitoring-console/FR-032` - the console asks no one to sign in, and the host's basic auth stands in front

The console SHALL open every page to a request with no session and SHALL keep no operator, account or sign-in of its own; the server's serve row puts basic auth in front of the whole site. It SHALL answer no sign-in, sign-out or operator enrollment route. The machine ingest at `/observe/v1` SHALL keep refusing a batch without a known source token. The console's own migration SHALL leave its database with no operator row. It SHALL offer no way to add, enroll or revoke a source: it lists the machines the platform enrolled on its own (`observability/FR-024`).

#### Scenario: every page renders without a session {#monitoring-console/FR-032/S1}
- **GIVEN** an enrolled source `mac-<n>` and a request with no session cookie
- **WHEN** it opens `/`, `/machines`, `/machines/mac-<n>`, `/waiting`, `/changes`, `/gates`, `/spend`, `/delivery` and `/metrics`
- **THEN** each answers 200, and `/machines` shows `mac-<n>`

#### Scenario: no route answers a sign-in {#monitoring-console/FR-032/S2}
- **WHEN** a request with no session sends `GET /sign-in`, `POST /sign-in`, `DELETE /sign-out` or `GET /enroll?token=x`
- **THEN** each answers 404 and none sets a session key other than the CSRF token

#### Scenario: the ingest still refuses a post without its machine key {#monitoring-console/FR-032/S3}
- **WHEN** `POST /observe/v1/metrics` arrives with no `authorization` header, or with `Bearer not-a-token`
- **THEN** the console answers 401 and stores no batch
- **AND** the same post under an enrolled source's token answers 200

#### Scenario: the migration leaves no operator, and a fresh database migrates {#monitoring-console/FR-032/S4}
- **GIVEN** a database holding an operator with a token, a passkey, a passkey challenge and an audit event
- **WHEN** the console's migration `EmptyTheOperatorTables` runs
- **THEN** `operators`, `operator_tokens`, `operator_passkeys`, `operator_passkey_challenges` and `operator_audit_events` hold no row, and every other table keeps its rows
- **AND** a database created empty and migrated over the console's migration paths ends at the console migration's version with the five tables present and empty

### Requirement: `monitoring-console/FR-001` - machines show their load and the work of each actor on them

The Overview SHALL show a card for every source the platform enrolled, with its kind, owner, status (`online`, `late` or `offline`), time of its last batch, and its CPU busy share, memory, disk and network now, each with a sparkline of the last hour. Under each source it SHALL group the work by actor: each coding loop by repository, each orchestrator session, the heavy-run seat and the deployer, with the actor's running count against its slots. Under each actor it SHALL show the task runs, gate runs, subagents and deploys running now, soonest expected end first: the first 5 in full and the rest folded under their count. A source with no batch yet SHALL be listed as `never reported`, not hidden.

The Machines page SHALL show one source at a time, picked by a tab per source and addressable by its own link. It SHALL show the source's facts (operating system, cores, memory, uptime, agent version, how it was enrolled) and its utilisation and saturation over the chosen range: CPU busy by mode, load against its core count, memory used, page cache and free, disk used per mount with the days until full at the last 7 days' rate, network received and sent, and the BEAM run queue and process count of a node it runs. Below them it SHALL show the source's work timeline, its busy hours and every run on it now, unfolded.

#### Scenario: a busy loop host shows its work by loop {#monitoring-console/FR-001/S1}
- **GIVEN** source `dev1` reporting every 10 s, running the loops of repositories `lagrange` with two task runs and one gate run and `resher` with one task run
- **WHEN** an operator opens the Overview
- **THEN** the card of `dev1` reads `online` with its CPU, memory, disk and network sparklines, and under it two loop groups: `lagrange` with 3 of its slots used, both task runs and the gate run with its step, and `resher` with its task run

#### Scenario: a known machine that never reported is listed {#monitoring-console/FR-001/S2}
- **GIVEN** host `mac-anna` enrolled by its orchestrator's connection and silent
- **WHEN** an operator opens the Overview or Machines
- **THEN** `mac-anna` is listed as `never reported` with its owner

#### Scenario: an orchestrator and a loop on one machine are two groups {#monitoring-console/FR-001/S3}
- **GIVEN** a developer Mac running an orchestrator session with one subagent and a local `lagrange` loop with one task run
- **WHEN** an operator opens the Overview
- **THEN** the Mac shows an orchestrator group holding the subagent and a loop group holding the task run, each with its expected end

#### Scenario: a loop with many runs folds the rest {#monitoring-console/FR-001/S4}
- **GIVEN** loop `lagrange` on `dev1` with 24 slots, all running
- **WHEN** an operator opens the Overview
- **THEN** the group reads 24 of 24 slots, lists the 5 runs that end soonest, and folds the other 19 under `+19 more running`

#### Scenario: a machine's page names when its disk fills {#monitoring-console/FR-001/S5}
- **GIVEN** `dev1` with 268 GB free on `/srv`, whose use grew 6.5 GB a day over the last 7 days
- **WHEN** an operator opens the `dev1` tab of Machines
- **THEN** the page reads `/srv` 268 GB free and full in about 41 days, beside its CPU by mode, load against 16 cores, memory, network and BEAM charts

#### Scenario: an orchestrator's lanes show under its group {#monitoring-console/FR-001/S6}
- **GIVEN** a Mac whose orchestrator has lane `lane/a` running `precommit` with a 600 s median, lane `lane/b` idle 5 minutes after a passed gate, and lane `lane/c` idle for 3 hours
- **WHEN** an operator opens the Overview
- **THEN** the Mac's orchestrator group reads 2 running and shows `lane/a` with its gate and expected end, `lane/b` with its last result and no expected end, and no `lane/c`

### Requirement: `monitoring-console/FR-002` - the Waiting page splits what waits by who can answer it and how long it waits

The console SHALL show the number of open asks, holds and items across the reporting loop hosts, the number per kind, and how many only a person can answer and how many an orchestrator may answer, read from each item's addressee. It SHALL show how long they wait: the median age of the open items per addressee, the oldest, and per kind each open item's age as a mark on a logarithmic scale from a minute to a week, with the overdue zone, the median and the oldest. Above the list it SHALL chart the open count per kind over time, the age by who can answer, and the time decided items took to be answered per day, median and 90th percentile, by who answered. The list SHALL be oldest first, filtered by who and by kind, in pages of at most 25, each row with its repository, change, reason, who placed it, its age and the command that answers or lifts it. An item that waits longer than the configured threshold, 24 hours by default, SHALL be marked overdue.

#### Scenario: an old hold is first and overdue {#monitoring-console/FR-002/S1}
- **GIVEN** an ask open 2 hours and a hold open 30 hours
- **WHEN** an operator opens Waiting
- **THEN** the hold is first, marked overdue, with its lift command, and the ask follows

#### Scenario: a change request waits on a person, a plan approval does not {#monitoring-console/FR-002/S2}
- **GIVEN** 30 open items: 4 change requests addressed to the person and 26 plan approvals addressed to the orchestrator
- **WHEN** an operator opens Waiting
- **THEN** it reads 30 open, 4 person only and 26 orchestrator can, and the list shows 25 rows on its first page and 5 on its second

#### Scenario: the wait reads per addressee {#monitoring-console/FR-002/S3}
- **GIVEN** three open items addressed to the person, aged 2, 20 and 50 hours, and two addressed to the orchestrator, aged 10 and 30 minutes
- **WHEN** an operator opens Waiting
- **THEN** it reads a median wait of 20 h for the person and 10 min for the orchestrator, the oldest 2.1 d, and 1 item overdue

### Requirement: `monitoring-console/FR-003` - the Changes page puts every change on a schedule with its estimate and its actual cost

The console SHALL show the changes of each repository counted by status, the tasks ticked of their total, and per change its status, level, who approved it, its tasks ticked of total, its estimated tokens (the sum of its task estimates), its actual tokens (the sum of the turn events that name it), their ratio, its forecast end, days in its status and the changes it depends on that are not archived.

It SHALL draw the changes as the dated plan of `monitoring-console/FR-036`, with the ladder and finish dates of `monitoring-console/FR-037` and the unplaced list of `monitoring-console/FR-038`. A chart SHALL plot each change's estimate against its actual tokens, or the projected total of a running change. A change waiting on a dependency that is not done SHALL be marked waiting and name it; one whose dependencies are done SHALL be marked ready. A change whose days in status pass the configured threshold, 7 by default, SHALL be marked stale.

#### Scenario: a blocked change names its blocker {#monitoring-console/FR-003/S1}
- **GIVEN** change `b` approved for 9 days and depending on draft `a`
- **WHEN** an operator opens Changes
- **THEN** `b` is marked stale and waiting, names `a` as its blocker, and starts on the schedule at the forecast end of `a`

#### Scenario: a change whose dependencies are done is ready {#monitoring-console/FR-003/S2}
- **GIVEN** change `c` approved with 0 of 5 tasks ticked, depending on archived `a`
- **WHEN** an operator opens Changes
- **THEN** `c` is marked ready with 0 of 5 tasks and the person or orchestrator that approved it

#### Scenario: a running change forecasts its end from measured cost {#monitoring-console/FR-003/S3}
- **GIVEN** repository `lagrange` whose finished changes spent 1.2 times their estimates and whose changes spent 40 000 tokens a day each over the last 14 days, and change `d` in progress with an estimate of 100 000 tokens, 3 of 5 tasks ticked and 60 000 tokens spent
- **WHEN** an operator opens Changes
- **THEN** `d` reads 60 000 tokens spent of 100 000 estimated and a forecast end 1.5 days from now

#### Scenario: the longest chain is the critical path {#monitoring-console/FR-003/S4}
- **GIVEN** in one repository chain `a` → `b` → `c` whose forecast ends last, and change `e` with no dependencies that ends earlier
- **WHEN** an operator opens Changes
- **THEN** `a`, `b`, `c` and their links are marked critical and `e` is not

### Requirement: `monitoring-console/FR-004` - the Gates page shows what each step costs and what it catches

The console SHALL show for a chosen range, per host and per step, the run count, outcomes (passed, failed, cached, unaffected) and the share taken from the cache, the median time it waited for a slot, its median and 95th percentile duration, wall time and its share of all gate time, the CPU seconds and peak memory once a run records them, and the failures it alone caught with the wall minutes spent per such catch. It SHALL show the wall time saved by cached and unaffected steps, and SHALL list the failed runs newest first with their change and step. A figure no run recorded SHALL read `not collected`, not zero.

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

### Requirement: `monitoring-console/FR-008` - the Overview shows what runs now, when it ends, and what lands and deploys

The Overview SHALL show the task runs, gate runs and subagents running now per actor, a timeline of the work of the last 2, 4, 8, 12 or 24 hours with a lane per slot, grouped by actor, and each running item's expected end, the CPU busy share and the memory used per machine over the chosen range, each repository's land queue, the last deploy per target with its result, and the Waiting split of `monitoring-console/FR-002`. CPU busy SHALL be the share of time the machine's cores were not idle, over all of its cores, so 100 % means every core was busy, with a line at 85 %. The land queue SHALL show the batch in proof with its changes, the step its lander is on and that step's expected end, the finished entries collecting for the next batch with their cheap checks, the size the next batch may take, and the last results. An expected end SHALL be the start plus the median of the last 5 green runs of the same kind on that machine, and an item with no such runs SHALL show no expected end rather than a guess.

#### Scenario: a running prepush shows when main moves {#monitoring-console/FR-008/S1}
- **GIVEN** repository `lagrange` with entry `land/1118c` at its lander's prepush step, started 10 minutes ago, whose last 5 green prepush runs on that host took a median of 31 minutes, and two entries queued behind it
- **WHEN** an operator opens the Overview
- **THEN** the land queue of `lagrange` shows `land/1118c` at prepush, its expected end in 21 minutes, and 2 collecting for the next batch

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

### Requirement: `monitoring-console/FR-010` - one switch narrows every page to a project

The console SHALL offer in its header a choice of all projects or one repository, and every page SHALL then show only that repository's changes, runs, waits, landings, deploys, gate runs and spend. An actor that serves several repositories, such as the heavy-run seat or an orchestrator, SHALL stay listed with only the chosen repository's work, and a source with no actor serving it SHALL be hidden. A figure shared by all projects, such as an account's weekly limit, SHALL keep its whole value and say that it is shared. The choice SHALL hold across pages and visits for the operator who made it.

#### Scenario: picking a project narrows the counts {#monitoring-console/FR-010/S1}
- **GIVEN** 40 open items, 15 of them for `resher`, and source `staging` running only a `lagrange` deployer
- **WHEN** an operator picks `resher` and opens Waiting, then the Overview
- **THEN** Waiting reads 15 open, and the Overview hides `staging`

#### Scenario: a shared seat keeps only the project's runs {#monitoring-console/FR-010/S2}
- **GIVEN** the heavy-run seat running two `lagrange` checks and one `resher` check
- **WHEN** an operator picks `resher` and opens the Overview
- **THEN** the seat reads 1 run and lists only the `resher` check, and the account limits on Spend read as shared by all projects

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

### Requirement: `monitoring-console/FR-021` - Overview shows the last deploy per target

The Overview SHALL show, per deploy target, the last `deploy.run` with its outcome or `running`, its release and its age. With no deploy reported in 30 days it SHALL say that no deploy was reported and that deploys come from `mix host.deploy`.

#### Scenario: the last deploy per target {#monitoring-console/FR-021/S1}
- **GIVEN** target `staging` deployed `ok` yesterday and now `running`, and target `prod` deployed `failed` an hour ago
- **WHEN** an operator opens the Overview
- **THEN** Deploys shows `staging` running and `prod` failed an hour ago

#### Scenario: no deploy reported {#monitoring-console/FR-021/S2}
- **GIVEN** no `deploy.run` subject
- **WHEN** an operator opens the Overview
- **THEN** Deploys says no deploy was reported and names `mix host.deploy`, and shows no `not collected` mark

### Requirement: `monitoring-console/FR-022` - the land queue shows the landing entry's steps and recent outcomes

Each repository's land queue SHALL show, for the entry being landed, the steps it has passed with each step's time, from its subject's changes, and SHALL show the outcomes of the entries closed in the last 24 hours, newest first, each with its branch, outcome and, for a failed or waiting one, its step and finding. An empty column SHALL say what it waits for.

#### Scenario: steps of the landing entry {#monitoring-console/FR-022/S1}
- **GIVEN** an entry being landed whose subject changed from step `rebase` to `compile` to `proof`
- **WHEN** an operator opens the Overview
- **THEN** its queue lists `rebase` and `compile` with their times and `proof` as the current step

#### Scenario: recent outcomes {#monitoring-console/FR-022/S2}
- **GIVEN** one entry closed `landed` and one closed `waiting` at step `proof` in the last 24 hours
- **WHEN** an operator opens the Overview
- **THEN** Recent shows the landed one and the waiting one with its step and finding

### Requirement: `monitoring-console/FR-023` - Metrics names each figure's writer and counts its records in the range

The Metrics catalog SHALL list every metric name, event kind and state kind a console page reads, each with the module that writes it, and SHALL count a state figure by its changes in the range. A figure with no writer SHALL say so; one with a writer and no record in the range SHALL say none arrived.

#### Scenario: a state figure counts its changes {#monitoring-console/FR-023/S1}
- **GIVEN** a `gate.run` subject that changed three times in the last day
- **WHEN** an operator opens Metrics with range 1d
- **THEN** the Gate runs row reads 3 records and names the gate runner as its writer

#### Scenario: every kind a page reads is listed {#monitoring-console/FR-023/S2}
- **GIVEN** the kinds the Overview, Machines, Waiting, Changes, Gates, Spend and Delivery pages read
- **WHEN** the catalog is built
- **THEN** each kind has a row, `lane.run` and `task_landed` among them
