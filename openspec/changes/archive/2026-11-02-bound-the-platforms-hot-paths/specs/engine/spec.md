## ADDED Requirements

### Requirement: `engine/FR-546` — a sweep's cost does not grow with idle tenants

The engine's per-minute sweeps SHALL make a number of queries that does not depend on how many active tenants have nothing to sweep.

#### Scenario: more idle tenants {#engine/FR-546/S1}
- **GIVEN** the query count of one pass with one tenant holding a lapsed run
- **WHEN** 50 idle tenants are added
- **THEN** the next pass makes the same number of queries and still handles that run under its own tenant
