## ADDED Requirements

### Requirement: `engine/FR-562` — a flow with no model step takes process defaults

A flow that declares no step with the `:model` executor and no `model`
section SHALL compile as if it declared `conversation(false)` and
`capacity(holds_tenant_slot?: false)`, and, when it declares no
`pipeline_name`, SHALL take the underscored last segment of its module name
as its pipeline name. An option the flow declares SHALL win over the
default. A flow with a model step SHALL keep the defaults it has today. Two
flows that resolve to the same pipeline name SHALL fail compilation naming
both modules.

#### Scenario: a model-free flow needs no agent options {#engine/FR-562/S1}
- **GIVEN** a flow module `Shop.ReferenceCapture` with one step whose `run` is a module and no `pipeline_name`, `conversation` or `capacity`
- **WHEN** a run of it is admitted
- **THEN** the run belongs to no thread, takes no tenant model slot, and records the pipeline `:reference_capture`

#### Scenario: a flow with a model step keeps the conversation {#engine/FR-562/S2}
- **WHEN** a flow declares one step with the `:model` executor and no `conversation`
- **THEN** its runs belong to a thread and take a tenant slot, as before

#### Scenario: an explicit option wins {#engine/FR-562/S3}
- **WHEN** a model-free flow declares `conversation(true)`
- **THEN** its runs belong to a thread

### Requirement: `engine/FR-563` — a flow's run reads in flow words

`Lagrange.Engine.Flow.status/2` SHALL return, for a run of a flow that the
caller's scope can read, its
current `step`, the steps it finished in order, its open `asks` by step, and
its outcome, using the step names the flow declares. Every event and PubSub
payload a flow run publishes SHALL carry a `step` key with the step name.
For one release after this change lands, those payloads SHALL also carry
the `stage` and `role` keys they carry today, with the same value.

#### Scenario: a person sees the step, not the stage {#engine/FR-563/S1}
- **GIVEN** a run of a flow paused on the `:approved` step's ask
- **WHEN** `Flow.status/2` reads it
- **THEN** it answers `step: :approved` and one open ask on `:approved`, and names no stage or role

#### Scenario: old subscribers keep working for one release {#engine/FR-563/S2}
- **WHEN** a flow run moves to its next step
- **THEN** the published payload carries `step`, `stage` and `role` with the same step name

### Requirement: `engine/FR-557` — a run names its subject

Admission SHALL accept an optional `subject`, a resource module and a
primary key, and SHALL refuse it with a named reason when the caller's
scope cannot read that record. The run SHALL store the subject, its events
and PubSub payloads SHALL carry it, and `Lagrange.Engine.Flow.runs_for/2`
SHALL return the runs of one subject that the caller's scope can read,
newest first. A run admitted without a subject SHALL behave as today.

#### Scenario: a record finds its run {#engine/FR-557/S1}
- **GIVEN** a run of `Shop.MonthClose` admitted with the subject `{Shop.Period, id}`
- **WHEN** `Flow.runs_for({Shop.Period, id}, scope)` reads it
- **THEN** it answers that run, and the run's step events carry the same subject

#### Scenario: a subject the caller cannot read is refused {#engine/FR-557/S2}
- **WHEN** a caller admits a run with the subject of a record of another tenant
- **THEN** admission is refused with a reason naming the subject, and no run is recorded

### Requirement: `engine/FR-558` — a deadline can be a moment

A `wait`'s `deadline` and a step's `deadline` SHALL accept, besides
milliseconds, `{module, function}` called as `(state, context)` that answers
a `DateTime`. The engine's clock SHALL treat the answer as the moment the
deadline passes, and a run past it SHALL continue at `on_deadline` as a run
past a deadline in milliseconds does. An answer that is not a `DateTime`
SHALL fail the step with a named reason.

#### Scenario: a deadline on a calendar day {#engine/FR-558/S1}
- **GIVEN** a wait whose deadline function answers the 25th of the month at 18:00 in the tenant's time zone
- **WHEN** the engine's clock passes that moment with no signal received
- **THEN** the run continues at the wait's `on_deadline` step

#### Scenario: a wrong answer fails the step by name {#engine/FR-558/S2}
- **WHEN** a deadline function answers `nil`
- **THEN** the wait fails with a reason naming the function, and the run does not wait forever


### Requirement: `engine/FR-559` — run transitions emit signals in their transaction

`Lagrange.Engine.Run` SHALL emit a signal in the transaction that moves a
run to `completed`, `failed`, `cancelled` or `expired`, including an
expiry that runs after another commit. Each signal SHALL carry the run
id, the pipeline, the step, the subject where there is one
(`engine/FR-557`), the outcome or reason, and the tenant. A rolled-back
transition SHALL emit nothing a durable listener receives. A product
resource SHALL be able to declare a listener on these signals, and
`mix lagrange.signals` SHALL list it.

#### Scenario: a finished run moves its subject {#engine/FR-559/S1}
- **GIVEN** a run admitted with a subject and a product listener on the run-completed signal with the durable delivery
- **WHEN** the run completes
- **THEN** the listener receives the subject and the outcome after commit, once, under the run's tenant

#### Scenario: an expired run is not silent {#engine/FR-559/S2}
- **GIVEN** a run parked on an ask whose gate's expiry passes
- **WHEN** the engine expires it
- **THEN** a listener on the run-expired signal receives the subject, in the same transaction as the run's move to `expired`
