## ADDED Requirements

### Requirement: `engine/FR-573` - a flow without identity options runs as one that declares the defaults

A pipeline that declares neither `conversation` nor
`capacity.holds_tenant_slot?` SHALL be admitted, run, and counted
against the tenant's slots exactly as the same pipeline declaring
`conversation: true` and `holds_tenant_slot?: true`. Code outside
`Lagrange.Engine.Pipeline.Info` SHALL NOT read those options from the
pipeline's DSL. The gate SHALL fail on such a read, naming the file and
the line.

#### Scenario: the defaults on the real path {#engine/FR-573/S1}
- **GIVEN** two model-free flows that differ only in that the second declares `conversation: true` and `holds_tenant_slot?: true`
- **WHEN** a run of each is started for one tenant and driven to the end
- **THEN** both are admitted with the same answer, each holds one tenant slot while it runs and none after it, and both record a conversation

#### Scenario: a read that bypasses Info {#engine/FR-573/S2}
- **GIVEN** a module under `packages/lagrange_engine/lib` that reads `holds_tenant_slot?` with `Spark.Dsl.Extension.get_opt/4`
- **WHEN** the gate runs
- **THEN** it fails naming that module's file and line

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
- **GIVEN** a flow module `Shop.ReferenceCapture` with one step whose `run` is a module and no `pipeline_name`, `conversation` or `capacity`
- **WHEN** a run of it is admitted
- **THEN** the run belongs to no thread, takes no tenant model slot, and records the pipeline `:reference_capture`

#### Scenario: a flow with a model step keeps the conversation {#engine/FR-562/S2}
- **WHEN** a flow declares one step with the `:model` executor and no `conversation`
- **THEN** its runs belong to a thread and take a tenant slot, as before

#### Scenario: an explicit option wins {#engine/FR-562/S3}
- **WHEN** a model-free flow declares `conversation(true)`
- **THEN** its runs belong to a thread
