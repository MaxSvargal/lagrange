## MODIFIED Requirements

### Requirement: `engine/FR-561` — a flow may park on a spent verification bound

A flow that declares `on_bound: :park` SHALL, when its verification bound
is spent, open a gate on the failing step that carries the last verdict,
instead of failing the run with `:verification_exhausted`. Deciding the
gate SHALL resume that step with a fresh bound. A flow without the
declaration SHALL fail as before. A person resuming a stopped step SHALL
give it a fresh bound too: the rounds counted before the stop are forgiven.

#### Scenario: parking {#engine/FR-561/S1}
- **WHEN** a flow with `on_bound: :park` spends its bound
- **THEN** the run is waiting, its gate carries the last verdict, and the run is not failed

#### Scenario: the default {#engine/FR-561/S2}
- **WHEN** a flow without the declaration spends its bound
- **THEN** the run fails with `:verification_exhausted`

#### Scenario: a resumed step starts a fresh bound {#engine/FR-561/S3}
- **GIVEN** a step stopped by a person at its third attempt
- **WHEN** the person resumes it
- **THEN** the step runs again with the two earlier rounds forgiven
