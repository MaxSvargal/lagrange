## ADDED Requirements

### Requirement: `deployment/FR-12262` - a run that waits for a seat keeps its place between its polls

Of two runs of one class that wait for a check seat, the one that asked first SHALL get the first seat that fits it, attached or detached. An attached run that `lagrange-mix` sends and the lane gate refuses SHALL hold one place in the queue detached runs wait in, by class, then arrival, and SHALL be told that place. The place SHALL stand while the run asks again, SHALL be given up when the run takes a seat, runs elsewhere or ends, and SHALL hold nobody back once the run has not asked for 90 seconds. A lane gate that knows no such place SHALL still take the run.

#### Scenario: the run that asked first runs first {#deployment/FR-12262/S1}
- **GIVEN** a host whose one seat is held and an attached run that waits for it
- **WHEN** five detached runs of the same class come after it and the seat is freed
- **THEN** the attached run takes the seat first, the five run after it, and the queue is empty at the end

#### Scenario: a run that is gone holds nobody back {#deployment/FR-12262/S2}
- **GIVEN** an attached run that waits for a held seat
- **WHEN** it is stopped, and when another one is killed outright and a detached run comes after it
- **THEN** the stopped run's place is gone at once, and the detached run takes the freed seat once the killed one has lapsed

#### Scenario: a lane gate from before the places takes the run {#deployment/FR-12262/S3}
- **GIVEN** a check host whose lane gate answers the new argument with its usage
- **WHEN** `lagrange-mix` sends it a run
- **THEN** the run takes the free seat
