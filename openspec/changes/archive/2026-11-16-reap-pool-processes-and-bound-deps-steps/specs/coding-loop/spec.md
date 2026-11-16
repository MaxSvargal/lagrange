## ADDED Requirements

### Requirement: `coding-loop/FR-475` - stopping a loop unit ends every process its turns started as a pool user

When a loop unit stops, for any reason and on each restart, the unit SHALL end every process that its turns started under a pool user, and no other process of that user, through the helper and the sudoers rule that start those turns, and a reap that fails SHALL be logged without failing the stop. See design D1.

#### Scenario: a stopped unit leaves nothing of its turns running {#coding-loop/FR-475/S1}
- **WHEN** a loop unit stops while a pool user's process, started by one of its turns, is still running
- **THEN** that process and its descendants are gone when the stop completes

#### Scenario: another loop's processes of the same user stay {#coding-loop/FR-475/S2}
- **WHEN** two loops of one owner run turns as the same pool user and one unit stops
- **THEN** the other loop's processes of that user are still running

#### Scenario: a refused reap does not fail the stop {#coding-loop/FR-475/S3}
- **WHEN** the helper refuses or the pool user does not exist during the reap
- **THEN** the unit still stops, and the log names the pool user and the exit status

#### Scenario: the host grants nothing new {#coding-loop/FR-475/S4}
- **WHEN** the owner's pool sudoers entry and the `lagrange-as` helper are rendered
- **THEN** both are the same as before this requirement, so the reap runs under the existing grant
