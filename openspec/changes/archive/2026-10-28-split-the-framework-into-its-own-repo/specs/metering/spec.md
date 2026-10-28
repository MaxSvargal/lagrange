## MODIFIED Requirements

### Requirement: `metering/FR-001` — a tenant reads its own consumption and no one else's

A tenant scope SHALL be able to read the consumption records referencing it, and
SHALL read no record referencing another tenant.

`Lagrange.Metering.ConsumptionRecord`'s moduledoc notes that a defect here exposes
every other tenant's spend, which is why the assertion is written as a frozen
test rather than left to the policy being present.

#### Scenario: two tenants, two answers {#metering/FR-001/S1}
- **WHEN** consumption has been recorded for two tenants and one of them reads
  its consumption
- **THEN** only its own records are returned
- **AND** the other tenant's records are absent, not merely unlabelled
