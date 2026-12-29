## ADDED Requirements

### Requirement: `coding-loop/FR-12293` - runs that die in boot on one cause are one critical item and cost one probe a tick

When two or more runs of one repository failed in phase `boot` since the last run that got past it, with the same last lines up to ids and numbers, the watch SHALL keep one critical item for the orchestrator at the tick that finds them, naming their count, those lines and the newest one's unit. While they stand it SHALL start at most one run per tick, and none while a run is still in `boot`; each change it holds back SHALL be named as waiting for that reason. The item SHALL close at the first tick after a run got past `boot`.

#### Scenario: two deaths on one cause are one item and one probe {#coding-loop/FR-12293/S1}
- **GIVEN** a repository with three approved changes and two runs that failed in `boot` with the same last lines but for an id and a number
- **WHEN** the watch ticks, ticks again while the probe is in `boot`, and ticks once more after the probe got past it
- **THEN** the first tick opens one critical item with the count, the lines and the unit and starts one run, the second starts none and opens no other item, and the third closes the item and starts the other two changes

#### Scenario: deaths on different causes hold nothing {#coding-loop/FR-12293/S2}
- **GIVEN** two runs that failed in `boot` with different last lines
- **WHEN** the watch ticks
- **THEN** it opens no item and starts every change it would have started
