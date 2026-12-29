## ADDED Requirements

### Requirement: `coding-loop/FR-10156` - the seat items name the lock holder most changes wait on

`Lagrange.Loop.Seat.holder/1` SHALL pick, from the watch's waiting lines whose cause is `claim` (`coding-loop/FR-10155`), the holder whose locks the most changes wait on, naming it by its change when the line names one, the first by name on a tie, and nil when no line waits on a lock. The seat-idle item (`coding-loop/FR-564`) and the seat-busy item (`coding-loop/FR-2132`) SHALL append "N changes wait on locks held by H" and up to three of those locks to their reason, and SHALL carry the holder in their data.

#### Scenario: the holder most changes wait on {#coding-loop/FR-10156/S1}
- **GIVEN** waiting lines of 25-a on the migration lock and of 26-b on the path lock of `docs/roadmap.md`, both "held by loop:/home/gate/loops/resher for change 24-x", 27-c on a shape lock held by d's loop, and 28-e waiting on 24-x
- **WHEN** the holder is picked
- **THEN** it is 24-x with 2 changes and those two locks, and a line that only waits on a change names no holder

#### Scenario: the seat-idle item names the holder {#coding-loop/FR-10156/S2}
- **GIVEN** a seat 3 below its target for 35 minutes with those waiting lines
- **WHEN** the seat-idle item opens
- **THEN** its reason holds "2 changes wait on locks held by 24-x: the migration lock" and its data holds the holder 24-x with 2 changes
