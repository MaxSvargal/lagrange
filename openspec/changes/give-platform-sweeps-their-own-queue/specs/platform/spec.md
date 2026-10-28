## ADDED Requirements

### Requirement: `platform/FR-071` — platform workers run on platform queues

The platform SHALL run its own workers and scheduled actions only on queues
it declares, and SHALL declare no queue named for a product capability. A
job already enqueued on a queue the platform stopped using SHALL still run
where a product keeps that queue, and SHALL be enqueued again on the new
queue by its schedule where none does.

#### Scenario: housekeeping runs without hosting {#platform/FR-071/S1}
- **WHEN** a product with no hosting capability boots with the platform's queues
- **THEN** passkey challenge expiry, idempotency-key pruning and the asset sweep run
- **AND** no queue named `hosting_reconcile` is started by the platform

#### Scenario: housekeeping does not wait behind hosting {#platform/FR-071/S2}
- **WHEN** a hosting reconcile job is executing in axonn
- **THEN** a due passkey challenge expiry job starts without waiting for it
