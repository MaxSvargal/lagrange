## ADDED Requirements

### Requirement: `platform/FR-104` — a migration's rollback runs on a real database

A migration's down SHALL run in the transaction mode the migration declares. A migration that keeps its DDL transaction SHALL NOT create an index concurrently.

#### Scenario: the expired-gate index rolls back and forward {#platform/FR-104/S1}
- **GIVEN** the engine's migrations that rekey `engine_gates_open_expiry` have run on a real database
- **WHEN** they roll back
- **THEN** the index stands on `tenant_id` and `expires_at` for open gates, and running the first forward again drops it
