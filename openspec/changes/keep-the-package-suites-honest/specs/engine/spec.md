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
