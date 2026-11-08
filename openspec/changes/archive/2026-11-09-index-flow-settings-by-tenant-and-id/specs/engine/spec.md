## ADDED Requirements

### Requirement: `engine/FR-604` - a tenant's flow settings are found by tenant and id

The table of `Lagrange.Engine.FlowSettings` SHALL have an index on
`(tenant_id, id)`, so a read of a tenant's settings by id does not scan
the table.

#### Scenario: the index exists {#engine/FR-604/S1}
- **GIVEN** the migrated engine database
- **WHEN** the indexes of `engine_flow_settings` are listed
- **THEN** one is keyed on `(tenant_id, id)`
