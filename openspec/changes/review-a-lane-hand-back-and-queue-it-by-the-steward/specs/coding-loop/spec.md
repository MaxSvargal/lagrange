## ADDED Requirements

### Requirement: `coding-loop/FR-908` - the steward reviews a lane that reports done and routes it by the reviewer's table

Under a grant of kind `lane_review` (`coding-loop/FR-904`), for each lane record (`coding-loop/FR-831`) whose lane exited 0 with a report whose last line is the lane's `-DONE` marker and whose branch is pushed, and that has no review row for its pushed tip, the steward SHALL run on that tip, in order, stopping at the first red: no uncommitted work, the trial merge and whole-tree checks of `mix gatehouse.handback`, the verdict record, the protected paths, the task records, the named apps and the ids, as the `lagrange-reviewer` skill lists them; then one read-only reviewer session on the lane's diff. It SHALL route: every check green and verdict `pass` to the landing intake under a grant of kind `queue`; a red check or verdict `block` to one item for the orchestrator with the numbered findings; an escalation finding to one person item; a second `unknown` to one item for the orchestrator. A lane whose landing needs an approval or a person step SHALL NOT be queued by the steward; it SHALL open one person item naming what is needed.

#### Scenario: a green lane is queued without a hand step {#coding-loop/FR-908/S1}
- **GIVEN** grants covering `lane_review` and `queue`, a lane record of `lane-a` with exit 0, a report ending `LANE-A-DONE`, a pushed `lane/lane-a` whose checks pass, and a fake reviewer answering `pass`
- **WHEN** the steward pass runs
- **THEN** the tip of `lane/lane-a` is pushed under the intake prefix once, and no item is opened

#### Scenario: a red check stops before the session {#coding-loop/FR-908/S2}
- **GIVEN** the lane of S1 whose tip ticks a task without a `Fault-injection:` line
- **WHEN** the steward pass runs
- **THEN** the fake reviewer is not called, nothing is queued, and one orchestrator item names the task and the missing line

#### Scenario: a lane whose draft needs an approval is not queued {#coding-loop/FR-908/S3}
- **GIVEN** the lane of S1 whose diff adds a draft change the landing would approve
- **WHEN** the steward pass runs
- **THEN** nothing is queued and one person item names the draft and the branch

#### Scenario: a failed lane is not reviewed {#coding-loop/FR-908/S4}
- **GIVEN** a lane record with exit 0 and a report ending `LANE-B-FAILED gate red`
- **WHEN** the steward pass runs
- **THEN** no check runs and one orchestrator item names the lane and the reason

### Requirement: `coding-loop/FR-909` - each lane review is one record with its timings

Each lane review SHALL write one row: lane, branch, tip, each check run and its result, the reviewer verdict, the route, the queue ref or the item key, the grant, and the minutes from the done marker's time to the route. Before it queues, the steward SHALL compare the pushed tip with the reviewed tip and review a moved tip again. `mix lagrange.loop steward --reviews` SHALL print the rows of the last 7 days and the median minutes from done to queue.

#### Scenario: a moved tip is reviewed again {#coding-loop/FR-909/S1}
- **GIVEN** a lane reviewed green at tip A whose branch is pushed to tip B before the queue act
- **WHEN** the steward pass runs
- **THEN** nothing is queued at A, a second row reviews B, and B is queued

#### Scenario: the listing shows the done-to-queue minutes {#coding-loop/FR-909/S2}
- **GIVEN** three review rows queued 3, 5 and 40 minutes after their done markers
- **WHEN** `steward --reviews` runs
- **THEN** it prints the three rows and a median of 5 minutes
