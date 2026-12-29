## ADDED Requirements

### Requirement: `coding-loop/FR-12421` - a check-in shows the seat queue

`mix lagrange.loop checkin` SHALL show, for the repository of each mirror of the host, the rows of `lagrange-lane-gate REPO queue` (`deployment/FR-12271`): the free seats, each holder and each waiting run with its refusal, all of them in the JSON. A host without the command or without seats of that repository SHALL have no such section. A command that fails SHALL be one row of `unread` with its exit and first line.

#### Scenario: a holder and a waiting run {#coding-loop/FR-12421/S1}
- **GIVEN** a seat held for two hours and a run that waits for memory
- **WHEN** a check-in runs
- **THEN** its section names both, the wait and the refusal, and the JSON holds both rows

#### Scenario: a queue that does not read {#coding-loop/FR-12421/S2}
- **GIVEN** a gate entry that fails, one that has no seats of the repository, and none
- **WHEN** a check-in runs with each
- **THEN** the first is one row of `unread` and the others add nothing
