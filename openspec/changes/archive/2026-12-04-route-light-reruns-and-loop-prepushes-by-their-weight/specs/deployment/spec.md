## ADDED Requirements

### Requirement: `deployment/FR-527` - a heavy run waiting in the queue keeps no lane-gate seat from a light run

`lagrange-lane-gate REPO` SHALL keep at least one lane-gate seat of the
repository for light runs (`mix precommit` and `precommit-step:NAME`): a
heavy gate (`prepush`, `step:NAME`) SHALL take a lane-gate seat only while
fewer than `LANE_GATE_SEATS` minus one seats are held by heavy gates, or
when the repository has a single seat, and SHALL otherwise be refused at
once with exit 75, its line naming the heavy
runs that hold the seats. A light run SHALL be refused for busy seats only
when every seat is held.

#### Scenario: a precommit finds a seat while prepushes wait in the heavy queue {#deployment/FR-527/S1}
- **GIVEN** a repository with 8 lane-gate seats, 7 of them held by prepushes waiting in the heavy queue
- **WHEN** a precommit and then another prepush arrive
- **THEN** the precommit takes the eighth seat and runs, and the prepush is refused with exit 75 and a line naming the 7 heavy holders

#### Scenario: light runs may hold every seat {#deployment/FR-527/S2}
- **GIVEN** a repository with 2 lane-gate seats, one held by a precommit
- **WHEN** another precommit arrives
- **THEN** it takes the second seat
