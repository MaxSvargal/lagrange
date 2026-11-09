## ADDED Requirements

### Requirement: `engine/FR-561` — a flow may park on a spent verification bound

A flow that declares `on_bound: :park` SHALL, when its verification bound
is spent, open a gate on the failing step that carries the last verdict,
instead of failing the run with `:verification_exhausted`. Deciding the
gate SHALL resume that step with a fresh bound. A flow without the
declaration SHALL fail as before.

#### Scenario: parking {#engine/FR-561/S1}
- **WHEN** a flow with `on_bound: :park` spends its bound
- **THEN** the run is waiting, its gate carries the last verdict, and the run is not failed

#### Scenario: the default {#engine/FR-561/S2}
- **WHEN** a flow without the declaration spends its bound
- **THEN** the run fails with `:verification_exhausted`
