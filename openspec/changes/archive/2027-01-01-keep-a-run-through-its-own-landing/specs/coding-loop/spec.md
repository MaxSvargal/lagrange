## ADDED Requirements

### Requirement: `coding-loop/FR-12500` - a run's own landing is not a hung turn

A live run unit whose branch stands in the repository's land queue under a live owner SHALL NOT be ended for silence at the turn bound, whether a lander works on that branch or no lander does. The silence bound of `coding-loop/FR-1993` SHALL still end it.

#### Scenario: a run's own landing inside the silence bound {#coding-loop/FR-12500/S1}
- **GIVEN** a live run silent past `limit_wait`, inside the silence bound, with no agent process, whose branch is in the land queue under a live owner
- **WHEN** the watch ticks with no lander, and again while the lander works on the run's branch
- **THEN** the loop is left alone by both ticks and no `run_ended` item opens

#### Scenario: a landing past the silence bound {#coding-loop/FR-12500/S2}
- **GIVEN** the same run silent past the silence bound
- **WHEN** the watch ticks
- **THEN** the loop is ended and the reason names the silence bound

#### Scenario: no live landing of the run {#coding-loop/FR-12500/S3}
- **GIVEN** a live run silent past `limit_wait`, inside the silence bound, with no agent process, whose queue entry names a process that is gone, or whose branch is not in the queue
- **WHEN** the watch ticks
- **THEN** the loop is ended
