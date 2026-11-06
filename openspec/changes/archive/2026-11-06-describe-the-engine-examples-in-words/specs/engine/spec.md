## MODIFIED Requirements

### Requirement: `engine/FR-562` — a flow with no model step takes process defaults

A flow declared with `flow do step ... end` that declares no step with
the `:model` executor and no `model` section SHALL compile as if it
declared `conversation(false)` and `capacity(holds_tenant_slot?: false)`,
and, when it declares no `pipeline_name`, SHALL take the underscored last
segment of its module name as its pipeline name. An option the flow
declares SHALL win over the default. A flow with a model step, and a flow
declared with roles and stages, SHALL keep the defaults it has today. Two
flows that resolve to the same pipeline name SHALL fail compilation
naming both modules.

#### Scenario: a model-free flow needs no agent options {#engine/FR-562/S1}
- **GIVEN** a flow module whose name ends in ReferenceCapture, with one step whose `run` is a module and no `pipeline_name`, `conversation` or `capacity`
- **WHEN** a run of it is admitted
- **THEN** the run belongs to no thread, takes no tenant model slot, and records the pipeline `:reference_capture`

#### Scenario: a flow with a model step keeps the conversation {#engine/FR-562/S2}
- **WHEN** a flow declares one step with the `:model` executor and no `conversation`
- **THEN** its runs belong to a thread and take a tenant slot, as before

#### Scenario: an explicit option wins {#engine/FR-562/S3}
- **WHEN** a model-free flow declares `conversation(true)`
- **THEN** its runs belong to a thread

### Requirement: `engine/FR-557` — a run names its subject

Admission SHALL accept an optional `subject`, a resource module and a
primary key, and SHALL refuse it with a named reason when the caller's
scope cannot read that record. The run SHALL store the subject, its events
and PubSub payloads SHALL carry it, and `Lagrange.Engine.Flow.runs_for/2`
SHALL return the runs of one subject that the caller's scope can read,
newest first. A run admitted without a subject SHALL behave as today.

#### Scenario: a record finds its run {#engine/FR-557/S1}
- **GIVEN** a run of a month-close flow admitted with the subject of one period record
- **WHEN** `Flow.runs_for/2` reads that subject with a scope that can read it
- **THEN** it answers that run, and the run's step events carry the same subject

#### Scenario: a subject the caller cannot read is refused {#engine/FR-557/S2}
- **WHEN** a caller admits a run with the subject of a record of another tenant
- **THEN** admission is refused with a reason naming the subject, and no run is recorded
