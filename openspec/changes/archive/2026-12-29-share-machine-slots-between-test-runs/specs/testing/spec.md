## ADDED Requirements

### Requirement: `testing/FR-9180` - waiting test lanes share eligible machine ports

Gatehouse SHALL honor earlier live machine-slot requests across worktrees
sharing a seat directory and port base. It SHALL preserve the planned pool
size, explicit pins, turn ports and the reserve of `testing/FR-1602`.
It SHALL distinguish a machine wait from test execution and report the port
and elapsed wait when a blocked lane starts.

#### Scenario: the next lane yields one free port to an older waiter {#testing/FR-9180/S1}
- **GIVEN** a waiting lane and two ports becoming free before it retries
- **WHEN** a later lane requests either port and another requests only the first
- **THEN** the later wide request can use the second and the first goes to the older waiter before the narrow request
- **AND** the completed requests leave no wait records

#### Scenario: a waiting lane can use recovered room {#testing/FR-9180/S2}
- **GIVEN** a single planned port held by another runner and fresh memory for two lanes
- **WHEN** load is high, then both measured averages fall below the configured ceiling
- **THEN** the unpinned head waits through high load and may take the second port without changing its plan
- **AND** missing measurements or a pinned count prevent expansion

#### Scenario: a local reservation can still be waiting {#testing/FR-9180/S3}
- **GIVEN** a lane holds a local pool reservation and waits for a machine slot
- **WHEN** the runner reports progress and publishes its board
- **THEN** both count it as waiting and progress names the machine wait
- **AND** after admission both can count it as running

#### Scenario: a higher port counts against the reserve {#testing/FR-9180/S4}
- **GIVEN** memory below reserve, an unpinned plan of one and a busy second lane port
- **WHEN** the first port is free
- **THEN** the lane waits until the other port is released or memory recovers

#### Scenario: higher measured cost limits borrowing {#testing/FR-9180/S5}
- **GIVEN** memory sufficient for a second default lane but insufficient for the measured lane
- **WHEN** a blocked head considers a higher port
- **THEN** it waits until memory covers its measured cost as well as the planned lanes and reserve
- **AND** admission writes one machine-slot wait event with elapsed milliseconds and port

### Requirement: `testing/FR-9181` - a local agent can collect a detached precommit

Gatehouse SHALL allow local submission of the normal precommit alias and
collection by id without holding a whole-run seat for the wait. Submission
SHALL identify a pending job. Only collection of the matching completed
job and a valid verdict for the current tree SHALL report a pass.

#### Scenario: two requests share one running check {#testing/FR-9181/S1}
- **GIVEN** an agent submitted a precommit and the worktree is unchanged
- **WHEN** another request arrives and a wait times out
- **THEN** both requests identify the same live job and the wait returns 75 without stopping the worker
- **AND** a changed tree cannot join that job, and collection returns a nonzero child exit even if the log claims success

#### Scenario: collecting the submitted tree {#testing/FR-9181/S2}
- **GIVEN** a previous precommit passed on this tree
- **WHEN** a new worker exits zero
- **THEN** collection requires this job's own valid green verdict on the tree that is still present
- **AND** an alias attempting to record another tree receives 75 and records no pass

#### Scenario: a worker result is unusable {#testing/FR-9181/S3}
- **GIVEN** a detached job has ended
- **WHEN** its completion record is missing or malformed
- **THEN** collection returns 75 and an unknown job cannot be collected

#### Scenario: two worktrees share an immutable submission {#testing/FR-9181/S4}
- **GIVEN** two linked worktrees at the same HEAD with identical submitted tree, base, actor, mode and verdict inputs
- **WHEN** both request a detached snapshot and one edits its input
- **THEN** one check reads the submitted content, both receive its id and the unrelated edit survives cleanup
- **AND** the edited worktree cannot claim a green result for its new contents

#### Scenario: the gate acknowledges a cache hit {#testing/FR-9181/S5}
- **GIVEN** a reusable verdict for the submitted tree
- **WHEN** the gate validates that verdict and skips its steps
- **THEN** it acknowledges the current job and the unchanged submitter can collect the result

#### Scenario: a pending loop task is idempotent {#testing/FR-9181/S6}
- **GIVEN** the runner submitted a task commit to its background worker
- **WHEN** it submits the same id again while that worker is live
- **THEN** one verdict is delivered and a retry after collection can run
