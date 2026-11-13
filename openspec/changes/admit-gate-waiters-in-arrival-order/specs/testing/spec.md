## ADDED Requirements

### Requirement: `testing/FR-1277` - a gate run waiting for a seat is served in arrival order

A gate run that waits for a heavy-run seat SHALL be admitted in the order it
began waiting. When a holder dies, the seat SHALL go to the oldest waiter. A
waiter whose process is gone SHALL not hold up those behind it.

#### Scenario: arrival order {#testing/FR-1277/S1}
- **GIVEN** one seat held, and runs A, B and C that began to wait in that order, C retrying fastest
- **WHEN** the seat frees three times
- **THEN** A, B and C take it in that order

#### Scenario: a waiter keeps its place when the holder dies {#testing/FR-1277/S2}
- **GIVEN** one seat held by H, waiters A then B, and a later run D
- **WHEN** H is killed with SIGKILL
- **THEN** A takes the seat, then B, then D

#### Scenario: a dead waiter leaves the queue {#testing/FR-1277/S3}
- **GIVEN** one seat held, waiters A then B, and A killed while it waits
- **WHEN** the seat frees
- **THEN** B takes it within five seconds
