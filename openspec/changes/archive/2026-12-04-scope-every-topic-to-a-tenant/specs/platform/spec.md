## ADDED Requirements

### Requirement: `platform/FR-340` - a topic that carries a tenant's data names the tenant

`mix pubsub.check` SHALL report, beside `platform/FR-120`, each publication of
an isolated resource whose topic names no tenant, and each function that
builds a topic with no tenant in its arguments, outside a shrinking allowance
that gives a reason for each.

#### Scenario: a publication with no tenant is reported {#platform/FR-340/S1}
- **WHEN** an isolated resource publishes `["documents", :id]`
- **THEN** the check reports the module, the line and the publication

#### Scenario: a publication that names the tenant passes {#platform/FR-340/S2}
- **WHEN** it publishes `[:tenant_id, :id]`
- **THEN** nothing is reported

#### Scenario: a topic function with no tenant is reported {#platform/FR-340/S3}
- **WHEN** a module defines `topic(project_id)` and no row allows it
- **THEN** the check reports it, and a row with a reason silences it
