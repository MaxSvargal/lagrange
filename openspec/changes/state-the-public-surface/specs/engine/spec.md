## ADDED Requirements

### Requirement: `engine/FR-547` — a run has one public way in

The engine SHALL offer one public module that starts a run and signals a run. That module SHALL return a refusal as one error value carrying a reason. The other modules that start or signal a run SHALL be internal.

#### Scenario: starting a run {#engine/FR-547/S1}
- **WHEN** a product starts a run on a thread with a message
- **THEN** it receives a view of that run

#### Scenario: a refused start {#engine/FR-547/S2}
- **WHEN** a start is refused, for example because the tenant has no credits
- **THEN** the product receives the error value holding the reason, and no run exists

#### Scenario: signalling a finished run {#engine/FR-547/S3}
- **WHEN** a product signals a run that has already finished
- **THEN** it receives the same error value, holding a reason that says so
