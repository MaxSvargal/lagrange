## ADDED Requirements

### Requirement: `engine/FR-548` — a sweep's tenant listing fetches one row per tenant

When a sweep lists the tenants holding work for a trigger, the database SHALL return one row per tenant, however many runs are due. The listing SHALL NOT leave out a tenant holding work. It MAY list a tenant whose own pass then finds nothing.

#### Scenario: a backlog {#engine/FR-548/S1}
- **GIVEN** the rows one listing of `:lapsed_stages` and of `:stranded` fetches
- **WHEN** two tenants each gain four runs due on each read
- **THEN** each listing fetches two more rows and names both tenants

#### Scenario: a run holding a sandbox {#engine/FR-548/S2}
- **GIVEN** a tenant with two stale runs, the older holding a sandbox, and a tenant whose only stale run holds a sandbox
- **WHEN** the `:stranded` trigger's scheduler runs a pass
- **THEN** both tenants are listed, the run with no sandbox gets a job, and neither run holding a sandbox does
