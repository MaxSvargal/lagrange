## ADDED Requirements

### Requirement: `coding-loop/FR-1591` - an entry is dropped or requeued without a red or a duplicate

`drop ENTRY` SHALL remove the entry from the queue and stop its run when it has one; the run SHALL be recorded as `stopped`, with no red line and no hold. `requeue ENTRY` SHALL stop the run as `stopped` and return the entry to its place in the queue once; it SHALL refuse when another entry for the same branch exists and name it.

#### Scenario: a dropped running entry leaves no hold {#coding-loop/FR-1591/S1}
- **GIVEN** an entry whose train run is in its prepush
- **WHEN** `drop` is run on it
- **THEN** the run ends `stopped`, the queue has no entry for the branch and no `HELD-RED` or red line is written

#### Scenario: a requeue keeps one entry {#coding-loop/FR-1591/S2}
- **GIVEN** a running entry
- **WHEN** `requeue` is run on it
- **THEN** the old run ends `stopped` and the queue holds one entry for the branch at its old place

#### Scenario: a duplicate is refused {#coding-loop/FR-1591/S3}
- **GIVEN** two entries for one branch
- **WHEN** `requeue` is run on the first
- **THEN** it refuses and names the second

### Requirement: `coding-loop/FR-1592` - a train is admitted on the check host before lane precommits

When a train's prepush and lane precommits wait for the same check host, the admission SHALL give the next free seat to the train. A run that is running SHALL NOT be stopped for it. A lane precommit that has waited over `lane_wait_minutes` (30 when unset) SHALL go first once.

#### Scenario: the train takes the free seat {#coding-loop/FR-1592/S1}
- **GIVEN** a free seat, a waiting lane precommit and a waiting train
- **WHEN** the admission picks
- **THEN** the train starts and the precommit keeps waiting

#### Scenario: a long-waiting precommit goes once {#coding-loop/FR-1592/S2}
- **GIVEN** the setting of S1 and a precommit that has waited 31 minutes
- **WHEN** the admission picks
- **THEN** the precommit starts

### Requirement: `coding-loop/FR-1593` - the train's load wait ends on the lane gate's admission

A train waiting for a quiet host SHALL ask the lane gate's admission (`deployment/FR-1586`) whether it would admit the run and start when it would, and SHALL print the host facts (pressure, free memory) it waited on.

#### Scenario: the train waits on pressure, not on load {#coding-loop/FR-1593/S1}
- **GIVEN** a host with a high load average from tasks in swap-in and a pressure reading under the bound
- **WHEN** a train waits for the host
- **THEN** it starts, and the printed facts name the pressure reading

#### Scenario: the train waits when the gate would refuse {#coding-loop/FR-1593/S2}
- **GIVEN** free memory under the reserve
- **WHEN** a train waits for the host
- **THEN** it keeps waiting and prints the free memory it waited on
