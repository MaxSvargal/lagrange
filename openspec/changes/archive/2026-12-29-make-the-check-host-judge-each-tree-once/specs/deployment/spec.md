## ADDED Requirements

### Requirement: `deployment/FR-1678` - a main prove waits for a seat, goes first and ends superseded

An attached `lagrange-lane-gate REPO prepush` whose commit is the tip of the mirror's default branch SHALL NOT be refused for held seats. It SHALL wait until a seat is free, print "the prove of main SHA waits for the next free seat", and take the next free seat. While it waits, every other claim of REPO SHALL be refused with 75 and "the prove of main SHA waits for the next free seat and goes first". Once the default branch no longer points at SHA, the waiting or running prove SHALL end with 75 and "lane-gate: main moved on from SHA; this prove is superseded".

#### Scenario: a main prove waits and goes first {#deployment/FR-1678/S1}
- **GIVEN** three seats, all held, and a prepush of the mirror's default branch tip
- **WHEN** a step:affected claim comes while the prove waits and a seat is then freed
- **THEN** the step:affected claim is refused naming the prove, and the prove takes the freed seat and runs

#### Scenario: a superseded prove ends {#deployment/FR-1678/S2}
- **GIVEN** a waiting main prove
- **WHEN** the default branch moves past its commit
- **THEN** it exits 75 with "this prove is superseded" and runs nothing

### Requirement: `deployment/FR-1679` - no alone rerun starts once the rerun time is up

A run with a deadline at its start SHALL get `GATEHOUSE_RERUNS_UNTIL`, its deadline less a sixth of its wall time, in seconds since the epoch. A test lane SHALL start no alone rerun at or after that time. It SHALL print "not rerun alone, the rerun time GATEHOUSE_RERUNS_UNTIL is up" for each test it did not rerun, and that lane SHALL stay failed.

#### Scenario: a failed test past the rerun time {#deployment/FR-1679/S1}
- **GIVEN** a lane whose test fails on its first run, and a rerun time already past
- **WHEN** the lanes run
- **THEN** the test runs once, the lane fails and the "not rerun alone" line names it

### Requirement: `deployment/FR-1680` - a kept green verdict answers the same tree, gate and main

A run that exits 0 SHALL keep its log, keyed by its tree, its gate and the tip of the mirror's default branch at its start, for one day. A later claim with the same tree, gate and tip SHALL print "lane-gate: tree TREE passed gate GATE on main SHA; answered from that verdict" and the kept log, and exit 0 without a run. A run that exits non-zero SHALL keep nothing.

#### Scenario: the same tree on the same main {#deployment/FR-1680/S1}
- **GIVEN** a green precommit of a tree
- **WHEN** the same tree's precommit is claimed again, and then again after main moves
- **THEN** the first repeat is answered from the verdict with no run, and the one after main moved runs

#### Scenario: a red keeps nothing {#deployment/FR-1680/S2}
- **GIVEN** a red precommit of a tree
- **WHEN** the same tree's precommit is claimed again
- **THEN** it runs

### Requirement: `deployment/FR-1681` - a claim takes the free seat on its base first

A claim SHALL take, among the free seats, first one whose clone's HEAD is the bundle's base, and otherwise the first free seat.

#### Scenario: the warm seat {#deployment/FR-1681/S1}
- **GIVEN** two free seats, the first one's clone on another commit and the second on the bundle's base
- **WHEN** a precommit is claimed
- **THEN** it runs on seat 2
