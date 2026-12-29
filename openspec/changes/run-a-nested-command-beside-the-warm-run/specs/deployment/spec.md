## ADDED Requirements

### Requirement: `deployment/FR-12263` - a command the warm run starts runs beside it

A mix command that a run in the loop host's warm checkout starts in that
checkout SHALL run there at once, with no seat, no queue and no turn of its
own, while that run lives. Any other command SHALL take its usual route.

#### Scenario: a nested command {#deployment/FR-12263/S1}
- **GIVEN** a light gate that runs in the warm checkout because every seat is busy
- **WHEN** it starts another mix command there
- **THEN** the command runs in the warm checkout at the run's low priority and no seat is asked

#### Scenario: a command that is not nested {#deployment/FR-12263/S2}
- **WHEN** a command carries the mark of a live local run outside the warm checkout, or the mark of an ended one inside it
- **THEN** it asks the check host for a seat
