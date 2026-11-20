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
