## ADDED Requirements

### Requirement: `engine/FR-549` — a flow step can reserve credits

A flow step SHALL be able to declare how many credits it costs. When it does, the engine SHALL
reserve them through its meter port before the step's body runs, under a key that every attempt
of that step's visit shares. A refusal SHALL park the run at `:budget_reached` with the limit
`credit_balance` and no body run. The engine SHALL settle the reservation when the step ends well
and close it, returning the rest, when the step fails. A step that declares no credits SHALL behave
as it did.

#### Scenario: a step reserves, runs and settles {#engine/FR-549/S1}
- **GIVEN** a step declaring 40 credits, with the fake meter holding a balance of 100
- **WHEN** the step finishes
- **THEN** the fake holds one settled reservation of 40, and the balance is 60

#### Scenario: a refusal parks before anything is sent {#engine/FR-549/S2}
- **GIVEN** a step declaring 40 credits that submits to a fake provider, with a balance of 10
- **WHEN** the run reaches it
- **THEN** the run parks at `:budget_reached` with the limit `credit_balance`, and the fake provider holds no job

#### Scenario: a failure returns the credits {#engine/FR-549/S3}
- **GIVEN** a step declaring 40 credits whose job the fake provider fails
- **WHEN** the step ends in failure
- **THEN** the balance is back to its starting amount

#### Scenario: a purchase resumes the run {#engine/FR-549/S4}
- **GIVEN** a run parked with the limit `credit_balance`
- **WHEN** the tenant buys a pack that covers it
- **THEN** the gate is lifted with the purchase as its reason, and the run reserves and continues

#### Scenario: a retry holds once {#engine/FR-549/S5}
- **GIVEN** a step declaring 40 credits that answers `{:retry, reason}` once and then finishes
- **WHEN** the step runs its two attempts
- **THEN** the fake holds one reservation, and the balance fell by 40
