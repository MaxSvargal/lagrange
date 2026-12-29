## ADDED Requirements

### Requirement: `coding-loop/FR-10157` - a returned landing's change starts before new work

`Lagrange.Loop.Train.returned/1` SHALL give the changes whose newest handed event (`land_queued`, `land_returned`, `land_red`, `landed`) is `land_returned`. The watch SHALL order those changes before every other startable change, and order each group by `coding-loop/FR-492`, so a free slot resumes a returned run before it starts new work. A returned change SHALL still wait on a conflicting lock, the seat's target and the machine's limit.

#### Scenario: a returned change takes the free slot {#coding-loop/FR-10157/S1}
- **GIVEN** startable changes a, b and zz, a seat target of one free slot, and zz returned
- **WHEN** the watch decides
- **THEN** it starts zz; with nothing returned it starts a

#### Scenario: the newest handed event decides {#coding-loop/FR-10157/S2}
- **GIVEN** zz queued then returned, y returned then queued again, and x landed
- **WHEN** the returned changes are read
- **THEN** they are only zz
