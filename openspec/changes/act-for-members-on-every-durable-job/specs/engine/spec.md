## ADDED Requirements

### Requirement: `engine/FR-591` - every durable job that acts for a person checks the person's membership

A durable job of a tenant, whether a signal delivery or a trigger, that runs with a stored user SHALL run its action only while that user is a member of the job's tenant, whatever module implements the listener or the trigger. A listener on a tenant signal delivered after commit that does not run through the platform's checked entry SHALL be reported by the signal listing, naming the listener and the entry to use.

#### Scenario: a plain listener on a tenant signal {#engine/FR-591/S1}
- **GIVEN** a product listener on a signal with a `tenant_id` argument, delivered by `AshOban.Signals`, implemented as a plain generic action
- **WHEN** the signal listing runs
- **THEN** it reports the listener by resource and action and names `Lagrange.Outbox.Listener` as the entry to use

#### Scenario: no path acts for a member who left {#engine/FR-591/S2}
- **GIVEN** generated tenants, users and memberships, and a job stored for user U in tenant T through each durable path the platform offers
- **WHEN** U's membership of T is withdrawn and the jobs run
- **THEN** no job's action runs with U as actor

### Requirement: `engine/FR-592` - a compensation carries a key that is the same on every run

Each compensation SHALL receive an idempotency key derived from the run, the step and the step's recorded result. A compensation run again after a crash, or by a second caller, SHALL receive the same key. The key SHALL be written on the compensation's result event.

#### Scenario: a crash between the answer and the event {#engine/FR-592/S1}
- **GIVEN** a run with one step whose compensation answers `:ok`, and the runner stopped after the answer and before the event is written
- **WHEN** the compensation is called again
- **THEN** the second call receives the same `idempotency_key` as the first, and the `:step_compensated` event carries it

#### Scenario: two steps, two keys {#engine/FR-592/S2}
- **GIVEN** a run with two compensated steps
- **WHEN** both are compensated
- **THEN** their keys differ
