## MODIFIED Requirements

### Requirement: `coding-loop/FR-10474` - a wait for the lander or a slot is not a hung turn

A live run unit whose loop's newest event is its wait for the lander or for a slot SHALL be excused as one under a `load:` hold is, up to the silence bound of `coding-loop/FR-1993`. A live run unit whose branch stands in the repository's land queue under a live owner, while a live lander works on another branch, SHALL be left alone whatever its newest event and however long it is silent.

#### Scenario: a task in the land queue {#coding-loop/FR-10474/S1}
- **GIVEN** a live run silent past `limit_wait`, inside the silence bound, with no agent process, whose newest event is `task_land_queued`
- **WHEN** the watch ticks, `task_landed` is recorded, and the watch ticks again
- **THEN** the loop is left alone by the first tick and ended by the second

#### Scenario: a change behind another landing {#coding-loop/FR-10474/S2}
- **GIVEN** a live run silent past `limit_wait` and the silence bound, with no agent process, whose branch is in the land queue while a live lander works on another branch
- **WHEN** the watch ticks, the lander turns to the run's own branch, and the watch ticks again
- **THEN** the loop is left alone by the first tick and ended by the second

## ADDED Requirements

### Requirement: `coding-loop/FR-12499` - a landing that holds the lock asks for a landing's seat

Every mix run a loop's landing starts while it holds the land lock SHALL carry `LAGRANGE_MIX_CLASS=land`, unless the run's environment already sets that variable, and no run after the landing SHALL carry it.

#### Scenario: the gate of a landing {#coding-loop/FR-12499/S1}
- **GIVEN** a branch queued by its run and no seat class in the environment
- **WHEN** the run lands it through the queue
- **THEN** its gate sees the seat class `land`, and the class is unset after the landing
