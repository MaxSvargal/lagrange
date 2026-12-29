## ADDED Requirements

### Requirement: `platform/FR-378` — a state change is decided by the row's state when it is written

An action of a platform resource that moves it from one state to another SHALL be decided by the state the row has when it is written, not by the copy its caller loaded. A caller whose row has left the states the action starts from SHALL be refused, SHALL write nothing and SHALL start none of the action's follow-up work.

#### Scenario: a late suspend does not undo the closing of a store {#platform/FR-378/S1}
- **GIVEN** an active store that two operators have loaded
- **WHEN** the first begins its offboarding and the second then suspends it from the earlier copy
- **THEN** the second is refused, the store stays in offboarding, and its audit events show no suspension

#### Scenario: eight callers suspend one store {#platform/FR-378/S2}
- **GIVEN** an active store that eight callers have loaded
- **WHEN** all of them suspend it
- **THEN** one succeeds, seven are refused, and its audit events show one suspension
