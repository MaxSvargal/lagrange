## ADDED Requirements

### Requirement: `testing/FR-1506` - a newer detached run of a branch supersedes the earlier one

Once a seat has started a run for `mix gatehouse.remote GATE --detach`, the
task SHALL cancel, through `cancel ID`, the earlier detached run this
repository started on the same seat for the same gate and branch, name it as
superseded, and record the new run in its place. The branch SHALL be the REF
when one is given, else the checkout's branch; with neither, the task SHALL
record and cancel nothing. A failed cancel SHALL be named and SHALL NOT fail
the new run's start.

#### Scenario: a second detach of a branch cancels the first {#testing/FR-1506/S1}
- **GIVEN** a seat that started detached run R1 of branch main for prepush
- **WHEN** `mix gatehouse.remote prepush --detach` starts run R2 of main on that seat
- **THEN** the seat is asked to `cancel R1`, the output names R1 as superseded by R2, and a third detach cancels R2 and not R1

#### Scenario: another gate or branch is left running {#testing/FR-1506/S2}
- **GIVEN** a seat that started detached run R1 of branch main for prepush
- **WHEN** a detached precommit of main, or a detached prepush of another branch, starts
- **THEN** the seat is asked to cancel nothing
