# observability Specification

## Purpose
What the platform tells an operator about its own behaviour, derived from
what products declare: spans and metrics for every declared operation, a
trace per run, service-level objectives and their alerts, health sweeps,
quality and funnel measures, and the operator screens that show them. A
product writes no instrumentation.

## Requirements

### Requirement: `observability/FR-001` — every declared operation emits a span, and its metadata holds identifiers only

Each of these SHALL emit a `start` event, then a `stop` or an `exception`
event: an Ash action call, a flow step, an effect delivery, a model call,
a tool run and a port call. The framework SHALL emit them. A product
SHALL NOT need to write any instrumentation for them. The `stop` event
SHALL carry the duration and an outcome of `ok` or `error`.

Each event's metadata SHALL be limited to identifiers and declared names:
the tenant id, the run id, the flow, the step, the action, effect, tool,
model or port it names, the attempt, the outcome, and the actor's kind.
The actor's kind is user, operator, system or none, never who the actor
is. Metadata SHALL NOT carry an attribute value, an argument, an
effect's payload, a prompt, a model's reply or an error message. A
violation of a code contract SHALL be emitted the same way, naming the
contract and the kind of clause, never the values that broke it.

#### Scenario: an Ash action call emits a span with its tenant and action id {#observability/FR-001/S1}
- **WHEN** a member invites a person to their tenant by email
- **THEN** the invitation's create action emits a start and a stop event, the stop carries a duration, the tenant's id, the action's id, the actor kind `user` and the outcome `ok`, and the invited email appears in neither event

#### Scenario: a flow step emits start and stop under its derived name {#observability/FR-001/S2}
- **WHEN** a run of a flow named `echo` executes its step `shout`
- **THEN** a start and a stop event named for flow `echo`, step `shout` are emitted, both carrying the run's id and tenant, the stop carrying the duration, and `axonn.flow.echo.step.shout.duration` is a defined metric

#### Scenario: prompt and reply content never appear in telemetry {#observability/FR-001/S3}
- **WHEN** a run's model step is asked an instruction holding a unique marker and replies with another
- **THEN** a model call's stop event is emitted, and no event the platform emits carries either marker in its metadata

### Requirement: `observability/FR-002` — a metric's name is derived from its declaration, and every referenced name must resolve

Each metric SHALL have one name, built from the id of the declaration it
measures, followed by its measure:

- `axonn.action.<domain>.<resource>.<action>`
- `axonn.flow.<flow>.run`
- `axonn.flow.<flow>.step.<step>`
- `axonn.flow.<flow>.check.<check>`
- `axonn.flow.<flow>.gate.<gate>`
- `axonn.effect.<effect>`
- `axonn.model.<flow>.<step>`
- `axonn.tool.<flow>.<tool>`
- `axonn.port.<port>.<callback>`
- `axonn.funnel.<funnel>.<step>`
- `axonn.contract.<module>.<function>_<arity>`
- `axonn.queue.<queue>`
- `axonn.health.<sweep>`

A product SHALL NOT name a metric. Every metric name under `axonn.`
that a dashboard, an alert rule or the platform's metric list refers to
SHALL resolve to a declaration or to a cataloged hand-written event.
The check SHALL fail and name the part that does not resolve, and the
pre-commit gate SHALL run it.

#### Scenario: a name referencing an undeclared step fails the check {#observability/FR-002/S1}
- **WHEN** the name check is given `axonn.flow.echo.step.nowhere.duration`, a name under an undeclared flow, and the declared names `axonn.flow.echo.step.shout.duration` and `axonn.flow.echo.step.say.count`
- **THEN** it reports the first two, naming `nowhere` and the undeclared flow, and accepts the declared ones

### Requirement: `observability/FR-003` — rate, errors and duration are measured per declaration, with wait, queue and cost

For every action, step, effect, model call, tool and port, the platform
SHALL define a count, an error count and a duration metric under its
derived name. It SHALL also measure:
- how long a step waited, and how long an ask stayed open before it was
  answered;
- how many jobs each queue holds that are available, scheduled or
  retrying;
- what each step's model calls cost, tagged by model. The cost comes
  from the metering ledger.

Per-tenant figures SHALL come from queries over the ledger and the run
records, not from a metric series per tenant.

#### Scenario: an effect delivery failure increments its error counter {#observability/FR-003/S1}
- **WHEN** an invitation's mail effect is attempted twice and its delivery fails both times
- **THEN** the effect's derived error counter counts two, its count counts two, and the attempts carry the tenant's id and no part of the payload

### Requirement: `observability/FR-004` — a run is one trace, rooted at its id

When tracing is on, every span produced on behalf of a run SHALL belong
to one trace whose id is the run's id. This covers each stage job, each
step, and each model, tool, action and query span inside them. It SHALL
hold however the job was enqueued: by a request, by a wait or timer,
by a signal, or from a process that held no span. A stage job's span
SHALL carry the run id as an attribute that the export allow-list lets
out. Exporting SHALL stay off in development and test and SHALL be set
from the environment in production.

#### Scenario: trace context crosses an Oban job boundary carrying the run id {#observability/FR-004/S1}
- **WHEN** tracing is on and a run is admitted and its stage job enqueued from a process holding no span, then drained
- **THEN** every stage job span and the step's span have the run's id as their trace id, and the stage job span exports the run id

### Requirement: `observability/FR-005` — a declared service-level objective derives its alert rules and error budget

A flow, a step or an action MAY declare an objective: a latency
percentile in milliseconds, a success ratio, or both. Each objective
SHALL derive:
- one alert rule per target, over the target's derived metric;
- an error budget of one minus the success ratio, over a 30-day window;
- a fast-burn and a slow-burn threshold, each judged over a long and a
  short window.

The platform SHALL evaluate the rules itself. It SHALL show each
objective's remaining budget and its firing alerts to operators, and
mail the operators when an alert starts firing.

#### Scenario: a declared SLO yields an alert rule {#observability/FR-005/S1}
- **WHEN** a flow declares `slo p95: 2_000, success: 0.99`
- **THEN** its rules include a latency rule over the flow's run duration at p95 under 2,000 ms and a success rule over the flow's run errors with an error budget of 0.01, each with a fast and a slow burn threshold, and every metric they name passes the name check

### Requirement: `observability/FR-006` — health sweeps report stuck runs, failed compensations and effect lag

A periodic health sweep SHALL measure:
- the runs that are running but whose stage lease has expired;
- the compensations that failed;
- the age of the oldest effect still waiting to be delivered.

It SHALL emit each figure as a metric. Each figure SHALL have a built-in
alert rule, so a stuck run, a failed compensation or a delivery lag past
its threshold alerts operators with no product declaring anything.

#### Scenario: an undelivered effect shows as delivery lag {#observability/FR-006/S1}
- **WHEN** an invitation's mail effect is recorded and not delivered, and the sweep runs an hour later
- **THEN** the sweep reports an effect delivery lag of at least an hour, and the built-in rule `axonn.health.effect_delivery_lag` exists

### Requirement: `observability/FR-007` — model quality is measured from declared checks, gates and edits

The platform SHALL count:
- each check's verdicts by verdict;
- each step's retries and repair loops;
- each gate's answers by decision, so its rejection rate is a ratio of
  its counters;
- the size of a person's edit to what a run produced, when the editing
  action declares which run it edits.

#### Scenario: a check's verdict is counted under the check's derived name {#observability/FR-007/S1}
- **WHEN** a run of flow `echo` judges its artifact with the check `heard`
- **THEN** one verdict event for flow `echo`, check `heard` is emitted with the check's verdict `passed` and the run's id, and `axonn.flow.echo.check.heard.verdicts` is a defined counter tagged by verdict

### Requirement: `observability/FR-008` — a funnel step is declared on an action and counted when it commits

An action MAY declare that it reaches a step of a named funnel. Each
call of that action that commits SHALL count once toward that step. A
call that fails or is rolled back SHALL count nothing. The count SHALL
carry the tenant's id and the actor's kind, never the action's input.

#### Scenario: a committed invitation reaches its funnel step once {#observability/FR-008/S1}
- **WHEN** a member invites a person and the invitation commits
- **THEN** the declared funnel step is counted once for the tenant, and the invited email is not in the event

#### Scenario: a rolled-back invitation reaches nothing {#observability/FR-008/S2}
- **WHEN** an invitation is created inside a transaction that rolls back
- **THEN** the funnel step is not counted

### Requirement: `observability/FR-009` — operators see the derived metrics in the admin console

The admin console SHALL serve a live metrics dashboard to signed-in
operators only. It SHALL list every derived metric under the same name
the platform defines, and no other `axonn.` name that fails the name
check. Anyone not signed in as an operator SHALL be sent to sign in.

#### Scenario: the admin dashboard shows the derived names, to operators only {#observability/FR-009/S1}
- **WHEN** an operator and an anonymous visitor each open the admin dashboard
- **THEN** the operator is served it, the visitor is redirected, and the dashboard's metric list includes every derived metric name and passes the name check

### Requirement: `observability/FR-010` — a node at rest exports little, and nothing a person caused is sampled away

A query span faster than the configured threshold (default 10 ms) and
with no parent span SHALL NOT be exported; a slower or failed one SHALL
be. Optional tiers SHALL also drop fast `begin` and `commit` spans under
a parent, or every fast query span under a parent. The root span of a job
whose worker an Oban crontab runs more than once an hour SHALL be
exported for one trace id in N (default 20), carrying a `SampleRate`
attribute of N that its children carry too and that the export
allow-list lets through. Every other span SHALL follow its parent's
decision, and a span with no parent SHALL be exported.

#### Scenario: a fast parentless query is dropped, a slow or failed one kept {#observability/FR-010/S1}
- **WHEN** query spans with no parent arrive at 0.9 ms, at 10 ms, and at 0.9 ms with an error, under the default threshold, and at 0.9 ms under a 0.5 ms threshold
- **THEN** only the first is dropped

#### Scenario: the tiers drop transaction control, or every fast query, under a parent {#observability/FR-010/S2}
- **WHEN** fast `begin`, `commit` and `SELECT` spans and a slow query arrive under a sampled parent, once per tier
- **THEN** the default keeps all; the transaction tier drops `begin` and `commit` only; the all tier drops every fast one and keeps the slow one

#### Scenario: a sub-hourly cron job's root is kept one in N {#observability/FR-010/S3}
- **WHEN** roots of an every-minute, an every-15-minutes and a daily crontab worker, and of a worker on no crontab, arrive, and an every-minute worker's job runs under a parent
- **THEN** the sub-hourly roots are kept for about one trace id in 20 and carry `SampleRate` 20; the daily and non-cron roots are kept; the job under a parent follows the parent

#### Scenario: a kept root's weight reaches the backend {#observability/FR-010/S4}
- **WHEN** a kept sub-hourly root has a child, and that root is exported through the egress allow-list
- **THEN** the child carries `SampleRate` 20, a dropped root's child is dropped, and the exported root carries `SampleRate` 20

### Requirement: `observability/FR-011` — internal telemetry names are the framework's

Span names, span attribute names and telemetry event names the framework
emits SHALL carry the `lagrange.` prefix and SHALL NOT vary by product. The
product SHALL be identified by the `service.name` resource attribute.

#### Scenario: a span names the framework {#observability/FR-011/S1}

- **WHEN** a run's model step is traced under the axonn release
- **THEN** its span name starts with `lagrange.` and the resource's `service.name` is the product's name

#### Scenario: the egress allowlist follows {#observability/FR-011/S2}

- **WHEN** an attribute named `lagrange.run.id` is set on a span
- **THEN** the exporter keeps it, and an `axonn.`-prefixed attribute set by framework code is not emitted
- **AND** for the pin that renames it, the exporter also emits it as `axonn.run.id`

### Requirement: `observability/FR-013` - an empty prefix reads every firing alert

The `:firing` read of `Lagrange.Observability.Alert` SHALL accept the empty string as its prefix and return every firing alert, so a caller asking for all of them does not fail.

#### Scenario: the empty prefix returns a firing alert {#observability/FR-013/S1}
- **GIVEN** a firing alert
- **WHEN** `Lagrange.Observability.firing_alerts!("", authorize?: false)` reads
- **THEN** the alert is in the result and no argument error is raised

### Requirement: `observability/FR-047` — enrolment and each goal are counted once per browser, per experiment and variant

The platform SHALL count a browser's enrolment in an experiment once, when
its assignment is first stored, and each declared goal once per browser
and experiment, when the product reports it, under the browser's variant.
A forced variant, a crawler and a goal the experiment does not declare
SHALL count nothing. The counts SHALL be tagged with the experiment's key
and the variant (and the goal), never the visitor id, and SHALL be
readable per minute through the platform's metric series.

#### Scenario: a browser counts once however often it returns {#observability/FR-047/S1}
- **WHEN** a browser is enrolled in `b`, reloads the page five times, and reports the goal `brief` three times
- **THEN** the series for that experiment show one enrolment and one `brief` under `b`, and no tag holds the visitor id

#### Scenario: forced, crawler and undeclared goals count nothing {#observability/FR-047/S2}
- **WHEN** a browser forced by the query reports a declared goal, a crawler opens the page, and an enrolled browser reports an undeclared goal
- **THEN** no enrolment or goal is counted for any of them

### Requirement: `observability/FR-017` - raw batches are kept by the day and expire a day at a time

The platform SHALL keep each received batch raw for the configured number of days, 7 by default, and SHALL remove an expired day of batches as a whole, without deleting rows one by one. A batch that arrives already older than the retention SHALL still be folded into the rollups and SHALL not be kept raw.

#### Scenario: an expired day goes at once {#observability/FR-017/S1}
- **GIVEN** a retention of 7 days and batches received on each of the last 9 days
- **WHEN** the expiry job runs
- **THEN** the batches of the two oldest days are gone, the other 7 days are untouched, and no `DELETE` statement ran

#### Scenario: a late batch is rolled up, not kept raw {#observability/FR-017/S2}
- **GIVEN** a retention of 7 days
- **WHEN** an agent sends a buffered batch whose points are 8 days old
- **THEN** its points are in the minute and hour rollups of their own minutes, and no raw batch of it is kept

### Requirement: `observability/FR-018` - every metric point is folded into minute and hour rollups of its source

Each metric point of a kept batch SHALL be folded into the rollup of its minute and its source, and each minute into the rollup of its hour. A source's minute rollups SHALL be kept 14 days and its hour rollups 400 days. A monotonic counter SHALL be folded as its increase since the previous point, and a decrease SHALL count as a reset whose increase is the new value. Folding the same batch twice SHALL leave the rollups as folding it once.

#### Scenario: a gauge folds into min, max, sum and count {#observability/FR-018/S1}
- **GIVEN** `system.cpu.utilization` points 0.2, 0.6 and 0.4 from one source within one minute
- **WHEN** they are folded
- **THEN** that minute's row holds min 0.2, max 0.6, sum 1.2 and count 3, and the hour's row counts them too

#### Scenario: a counter reset is not a negative increase {#observability/FR-018/S2}
- **GIVEN** counter points 100, 160 and then 20 after a restart
- **WHEN** they are folded
- **THEN** the increase is 60 plus 20, 80

#### Scenario: a repeated fold changes nothing {#observability/FR-018/S3}
- **WHEN** the fold job runs twice over the same batches
- **THEN** every minute and hour row equals its value after the first run

### Requirement: `observability/FR-019` - a series is read at the finest resolution its range allows

Reading a metric of a source over a range SHALL answer from raw batches for a range up to 6 hours, from minute rollups up to 14 days and from hour rollups beyond, SHALL return at most 2,000 points by moving to the next coarser resolution, and SHALL name the resolution it used. A range with no data SHALL answer an empty series, not an error.

#### Scenario: the range picks the resolution {#observability/FR-019/S1}
- **WHEN** one metric of one source is read for the last hour, the last 7 days and the last 90 days
- **THEN** the answers name `raw`, `minute` and `hour`, each with at most 2,000 points

#### Scenario: too many points move it coarser {#observability/FR-019/S2}
- **WHEN** a metric is read for the last 6 hours from a source sending every second
- **THEN** the answer names `minute` and holds 360 points

#### Scenario: a silent source reads empty {#observability/FR-019/S3}
- **WHEN** a metric no source has sent is read
- **THEN** the answer is an empty series naming its resolution

### Requirement: `observability/FR-020` - a state record replaces its subject and leaves one event of the change

A state record SHALL replace the current value of its subject, and SHALL append one event that names the subject with its old and new value only when the value changed. Reading a subject's history SHALL return those events. State SHALL never be kept as a sampled series.

#### Scenario: a repeated state leaves no event {#observability/FR-020/S1}
- **GIVEN** the subject `openspec.change/keep-the-live-cluster` with the value `approved`
- **WHEN** the same value is received twice and then `in-progress`
- **THEN** the current value is `in-progress` and its history holds one event, from `approved` to `in-progress`

### Requirement: `observability/FR-021` - a kept record is published once to live readers

Each kept batch SHALL be published once to its source's topic, and each state change once to the topic of its subject's kind, after the record is committed. A reader that subscribes after a record was published SHALL not receive it.

#### Scenario: a subscriber hears a batch once {#observability/FR-021/S1}
- **GIVEN** a process subscribed to source A's topic
- **WHEN** A's batch with sequence 7 is received twice
- **THEN** the process receives one message naming sequence 7

### Requirement: `observability/FR-022` - a loop host reports its changes, waits, runs and land queue as state

A host that runs a coding loop SHALL report, once a minute, one state record per open OpenSpec change of each repository it serves (status, level, depends_on, tasks ticked of total, who approved it and days in status), per open hold, ask and item (its kind and addressee), per running task run, per land queue entry (its position, and for the entry being landed the lander's step and that step's start), and per run kind the median wall time of its last 5 green runs on that host. It SHALL also report one state record per running gate run, subagent, heavy seat run and deploy, under `gate.run/<id>`, `agent.run/<id>`, `seat.run/<id>` and `deploy.run/<id>`, with its repository, its kind, its start and, for a subagent, its orchestrator session; per host and kind the median under `seat.median/<host>/<kind>`; per repository its loop slots under `loop.slots/<host>/<repo>`; per account it uses, one record `account.limit/<account>` with the used share of the current limit window and the window's name; and the `openspec.change` value SHALL carry the change's estimate and its tokens and dollars spent, summed from the loop's turn records. It SHALL report a closed subject once with the value `closed`. Its gate runs SHALL keep arriving as events through the forwarded event log. For a source whose forwarded events carry actor `orchestrator`, the ingest SHALL derive one state per lane under `lane.run/<source>/<repo>/<lane>` from its `gate_step`, `gate_run` and `task_landed` events: while a gate runs, the gate and its start; after the gate ends, idle with its last result; `closed` after `task_landed`; the main branch skipped. Per gate it SHALL derive the median wall time of its last 5 passed runs on that source under `gate.median/<source>/<gate>`.

#### Scenario: a change moving to in-progress is one state change {#observability/FR-022/S1}
- **GIVEN** a loop host whose repository holds change `c1` with status `approved`
- **WHEN** the loop claims `c1` and the host reports twice in the next two minutes
- **THEN** the subject `openspec.change/c1` reads `in-progress` and its history holds one change, from `approved` to `in-progress`

#### Scenario: a lifted hold is reported closed once {#observability/FR-022/S2}
- **GIVEN** an open hold on change `c2` reported as state
- **WHEN** the hold is lifted and the host reports three times
- **THEN** the subject of that hold reads `closed` and its history holds one change to `closed`

#### Scenario: the lander's step is reported with its start {#observability/FR-022/S3}
- **GIVEN** a land queue holding `land/a` being landed at its prepush step and `land/b` queued
- **WHEN** the host reports
- **THEN** the subject of `land/a` reads position 1, step `prepush` and the step's start, and the subject of `land/b` reads position 2 with no step

#### Scenario: a running subagent is state until it ends {#observability/FR-022/S4}
- **GIVEN** a loop host whose orchestrator session `o1` starts subagent `a1`
- **WHEN** the host reports while `a1` runs and again after it ends
- **THEN** the subject `agent.run/a1` reads its repository, kind, start and session `o1`, and then reads `closed` once

#### Scenario: an account's limit use and a change's spend are state {#observability/FR-022/S5}
- **GIVEN** a loop host using account `acc1` at 40 % of its weekly window, and change `c3` whose turns spent 1200 tokens
- **WHEN** the host reports
- **THEN** the subject `account.limit/acc1` reads used `0.4` and window `weekly`, and `openspec.change/c3` carries tokens spent `1200` and its dollars

#### Scenario: an orchestrator's lane is state while it gates {#observability/FR-022/S6}
- **GIVEN** a Mac whose orchestrator lane `lane/a` writes a `precommit` step that ended at 10:00:10 after 4 s, beside a step on `main` and a `loop` actor's step on `lane/b`
- **WHEN** the ingest keeps the batch, and then the batch holding that run's `gate_run`
- **THEN** `lane.run/<mac>/lagrange/lane/a` reads gate `precommit` since 10:00:06, then no gate and the last result `precommit passed`; no subject is written for `lane/b` or `main`

### Requirement: `observability/FR-025` - every event record is kept as a row for as long as hour rollups

The ingest SHALL write each event record of a batch it accepts as one event row with its source, kind, time, dimensions and data, in the same transaction as the batch, whether or not the batch itself is kept raw. An event SHALL be kept once per source and event id: the envelope's `id`, else a digest of the envelope, so a replayed or re-sent record writes no second row. An event row SHALL be kept 400 days by its time and pruned after, and an event whose time is already past that age SHALL be dropped at ingest while the rest of its batch is kept. An event whose `at` is missing or unreadable SHALL be kept at its batch's time and marked as estimated, never refused (design D2).

#### Scenario: a replayed batch writes no duplicate events {#observability/FR-025/S1}
- **GIVEN** a batch of sequence 41 holding 3 event records
- **WHEN** the source sends it twice, and then sends a new batch of sequence 42 holding the same 3 records
- **THEN** every answer is 200 and the source has 3 event rows

#### Scenario: events outlive their raw batch {#observability/FR-025/S2}
- **GIVEN** a `gate_run` event received 20 days ago, whose raw batch has expired with its day partition
- **WHEN** the events of kind `gate_run` of the last 30 days are read
- **THEN** that event is read with its source, `repo` and data

#### Scenario: a late batch keeps its events and drops the expired one {#observability/FR-025/S3}
- **GIVEN** a batch whose sequence is older than the raw retention, holding one event of 10 days ago and one of 401 days ago
- **WHEN** it is received
- **THEN** the answer is 200, the 10-day-old event is a row, the 401-day-old one is not, and no raw batch is kept

#### Scenario: a malformed time is kept at the batch's time {#observability/FR-025/S4}
- **GIVEN** a batch of sequence time 12:00:00 holding an event whose `at` is `yesterday`
- **WHEN** it is received
- **THEN** the event row's time is 12:00:00 and it is marked estimated

### Requirement: `observability/FR-026` - events and their counts are read from the rows by kind and time

Reading the events of given kinds in a range, optionally of one repository, and the count and last time of each event kind in a range SHALL select event rows by kind and time and SHALL NOT read raw batches. The events SHALL come oldest first, each with its source, kind, time, dimensions and data.

#### Scenario: a read touches only the kinds asked for {#observability/FR-026/S1}
- **GIVEN** in the last day 1,000 `gate_steps` events and 5 `step_red` events of repository `lagrange` and 2 `step_red` of `resher`
- **WHEN** the `step_red` events of the last day of `lagrange` are read
- **THEN** 5 events are answered oldest first, and the query plan reads the `(kind, at)` index, not the batches

#### Scenario: counts reach past the raw retention {#observability/FR-026/S2}
- **GIVEN** 4 `gate_run` events 10 days ago and 1 today, with the raw batches of 10 days ago expired
- **WHEN** the event counts of the last 30 days are read
- **THEN** `gate_run` reads count 5 with today's event as its last time

### Requirement: `observability/FR-027` - the agent sends a run's green steps as one summary

The agent SHALL send the `gate_step` rows of one gate run whose status is `ok`, `cached` or `unaffected` as one `gate_steps` event, at the run's time, holding per step and status its count, its summed seconds and the step's measured fields (slot wait, CPU seconds summed, peak memory as the maximum). A step whose status is anything else, and a green step with a `step_flake` row in the same run, SHALL be sent as its own row, as SHALL every other event kind. The summary's id SHALL be derived from the ids of the rows it holds, so sending the same rows again gives the same id. The events file SHALL stay as gatehouse wrote it.

#### Scenario: a green run is two records {#observability/FR-027/S1}
- **GIVEN** a run of 33 steps, 30 `ok` and 3 `cached`, followed by its `gate_run` row
- **WHEN** the agent forwards them
- **THEN** it sends one `gate_steps` event with 33 step counts in total and one `gate_run` event, and no `gate_step` event

#### Scenario: a red and a flaky step stay individual {#observability/FR-027/S2}
- **GIVEN** a run where `credo` failed, `dialyzer` passed with a `step_flake` row, and 20 steps passed
- **WHEN** the agent forwards the run
- **THEN** it sends `gate_step` events for `credo` and `dialyzer`, the `step_flake` event, one `gate_steps` event for the 20 steps and the `gate_run` event

#### Scenario: a run cut by the read is summarized once {#observability/FR-027/S3}
- **GIVEN** a run whose first 10 green steps are in the file when the agent reads it and whose other steps and `gate_run` are appended before the next read
- **WHEN** the agent reads twice
- **THEN** it has sent one `gate_steps` event holding every green step of the run

### Requirement: `observability/FR-028` - a new events file is sent live first, then its history at a capped rate

When the agent meets an events file it has no position for, it SHALL forward the file's rows of the 24 hours before its last row first and keep forwarding new rows from there, and SHALL send the older rows in the background, oldest first, at no more than its backfill rate per interval (1,000 rows by default), until it reaches the file's start. An agent that already holds a position for a file without a finished backfill SHALL backfill the rows before that position once. The backfill position SHALL survive a restart, and live rows SHALL never wait for backfill.

#### Scenario: pages fill before the history is sent {#observability/FR-028/S1}
- **GIVEN** an events file of 95,000 rows of which 800 are from the last day, and a backfill rate of 1,000 rows
- **WHEN** the agent runs its first interval
- **THEN** the first batches sent hold those 800 rows, and at most 1,000 older rows are sent in that interval

#### Scenario: the backfill ends at the file's start, oldest first, across a restart {#observability/FR-028/S2}
- **GIVEN** a backfill of 3,000 rows at a rate of 1,000
- **WHEN** the agent runs one interval, restarts, and runs three more
- **THEN** the older rows are each sent once, oldest first, and the fourth interval sends no backfill row

#### Scenario: an upgraded agent backfills what it sent before {#observability/FR-028/S3}
- **GIVEN** an agent whose position in a file is its end from an earlier version, with no backfill recorded
- **WHEN** it runs until its backfill ends
- **THEN** every row of the file has been sent once more, and the ingest holds each event once

### Requirement: `observability/FR-029` - one agent per machine forwards every events file on it under one source

One agent SHALL run per machine under that machine's single source. It SHALL take any number of events files, keep a position and backfill per file, and send host metrics once per interval however many files it forwards. Each forwarded event SHALL keep the `repo` its row names. Merging a source into another SHALL move its event rows to the other source, skipping those the other already holds, and revoke it; its raw batches and rollups SHALL stay readable under it until they expire.

#### Scenario: two repositories on one machine are one source {#observability/FR-029/S1}
- **GIVEN** an agent on `dev1` given the events files of `lagrange` and `resher`
- **WHEN** one row is appended to each and one interval passes
- **THEN** one source `dev1` receives one host sample and both events, one with `repo` `lagrange` and one with `repo` `resher`

#### Scenario: a per-product source merges into the machine's {#observability/FR-029/S2}
- **GIVEN** source `dev1-resher` with 50 event rows, 10 of which source `dev1` also holds after its backfill
- **WHEN** `dev1-resher` is merged into `dev1`
- **THEN** `dev1` holds the 50 events once each, `dev1-resher` holds none and is revoked, and its token is refused

### Requirement: `observability/FR-030` - request bodies travel gzip-compressed

The agent SHALL send each batch gzip-compressed with `content-encoding: gzip`, and SHALL resend a batch uncompressed and stop compressing when the ingest answers 415. The ingest SHALL accept a gzip body and a plain one, SHALL apply its size limit to the inflated body, and SHALL answer 413 naming the limit when the body inflates past it.

#### Scenario: a gzip batch is kept like a plain one {#observability/FR-030/S1}
- **GIVEN** the same batch sent once plain with sequence 1 and once gzip-compressed with sequence 2
- **WHEN** both are received
- **THEN** both answers are 200 and the two kept batches hold equal records

#### Scenario: a body that inflates past the limit is refused {#observability/FR-030/S2}
- **GIVEN** an ingest limit of 1 MB
- **WHEN** a source sends a 20 KB gzip body that inflates to 50 MB
- **THEN** the answer is 413 naming the limit, after inflating no more than the limit

#### Scenario: an ingest without gzip still gets the batch {#observability/FR-030/S3}
- **GIVEN** an ingest that answers 415 to a compressed body
- **WHEN** the agent sends a batch
- **THEN** the batch is kept from its uncompressed resend, and no batch is dropped

### Requirement: `observability/FR-031` - the ingest logs a batch as one line without its records

The ingest SHALL log each batch it answers as one line with the source name, route, sequence, record count, body bytes and answer status, and SHALL NOT log a record, a payload or the parameters of the queries that write them, at any log level.

#### Scenario: a debug log holds no payload {#observability/FR-031/S1}
- **GIVEN** the log level `debug` and a batch of 500 event records, one holding the text `marker-7f3a`
- **WHEN** it is received
- **THEN** the log holds one line for the batch with its source, sequence, `500` and `200`, and no line holds `marker-7f3a`

### Requirement: `observability/FR-032` - the agent reports its machine's memory alarm

The agent SHALL set the system memory alarm to a configured share of total memory (0.9 by default) and SHALL send `system.memory.alarm` each interval, 1 while the alarm is raised and 0 otherwise. It SHALL log the alarm once when raised and once when cleared, not every interval.

#### Scenario: a raised alarm is a metric {#observability/FR-032/S1}
- **GIVEN** an agent whose memory alarm is raised during its second interval and cleared during its fourth
- **WHEN** five intervals pass
- **THEN** `system.memory.alarm` reads 0, 1, 1, 0, 0, and the log holds one raise line and one clear line

### Requirement: `observability/FR-039` - the gate runner reports each run while it runs

A gate run SHALL keep one record of itself under the checkout's `gatehouse/gate-runs/` from its start to its end, with its gate, repository, change or lane and start, and SHALL remove it when it ends, whatever its outcome. A loop host's state reporter SHALL send each record younger than a day as `gate.run/<id>` with status `running`, and SHALL close the subject once the record is gone.

#### Scenario: a running gate is a running subject {#observability/FR-039/S1}
- **GIVEN** a loop checkout where a precommit run started 2 minutes ago and still runs
- **WHEN** the state reporter reports
- **THEN** a `gate.run` subject reads `running` with gate `precommit` and its start, and after the run ends the next report closes it

#### Scenario: a failed run removes its record {#observability/FR-039/S2}
- **GIVEN** a gate run whose compile step fails
- **WHEN** the run ends
- **THEN** no record of it is left under `gatehouse/gate-runs/`

### Requirement: `observability/FR-040` - every subagent is reported as a run, with or without a loop

The loop runner SHALL keep one subagent record per subagent its session starts, from the `tool_use` that starts it to its `tool_result`, so the loop's state reporter sends it as `agent.run`. The subagent hook SHALL also append an `agent_run` event at a subagent's start and stop, and the ingest SHALL derive from a source's forwarded `agent_run` events one `agent.run/<source>/<id>` state per subagent, `running` from its start and closed at its stop or a day after its start.

#### Scenario: two subagents of one loop turn are two runs {#observability/FR-040/S1}
- **GIVEN** a recorded loop turn stream that starts two subagents and ends one
- **WHEN** the runner reads it
- **THEN** one subagent record is left, for the subagent that has not ended

#### Scenario: an orchestrator's subagent is derived from its events {#observability/FR-040/S2}
- **GIVEN** a batch from a source with no loop holding an `agent_run` start for `a1` and, a minute later, its stop
- **WHEN** the ingest keeps the batch
- **THEN** `agent.run/<source>/a1` was `running` and is now closed

### Requirement: `observability/FR-041` - every deploy is reported as a run with its outcome

`mix host.deploy` SHALL append a `deploy_run` event at its start and one at its end, with the target, the release sha and, at the end, the outcome `ok` or `failed`, whether the deploy succeeded or not. The ingest SHALL derive from them one `deploy.run/<source>/<target>` state: `running` from the start, then the outcome with its end time.

#### Scenario: a deploy is running, then done {#observability/FR-041/S1}
- **GIVEN** a batch with a `deploy_run` start for target `staging`
- **WHEN** a later batch holds its end with outcome `ok`
- **THEN** `deploy.run/<source>/staging` read `running` and now reads `ok` with its end time

#### Scenario: a failed deploy records its end {#observability/FR-041/S2}
- **GIVEN** `mix host.deploy` whose converge fails
- **WHEN** the task exits
- **THEN** the checkout's events hold a `deploy_run` end with outcome `failed`

### Requirement: `observability/FR-042` - a land entry closes with its outcome

When a land queue entry leaves the queue, the loop's state reporter SHALL close its `land.entry` subject with the outcome the land queue recorded for it: `landed`, `failed` or `waiting`, the step and the finding. An entry gone with no recorded outcome SHALL close as `closed`.

#### Scenario: a failed landing keeps its step {#observability/FR-042/S1}
- **GIVEN** a land entry that failed at step `proof` with a finding
- **WHEN** the state reporter reports after it left the queue
- **THEN** its subject closes with status `failed`, step `proof` and the finding
