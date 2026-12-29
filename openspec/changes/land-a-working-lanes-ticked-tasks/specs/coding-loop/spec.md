## ADDED Requirements

### Requirement: `coding-loop/FR-12414` - the ticked tasks of a lane that still works are offered for landing

On a host with lane reports, each act pass of the steward SHALL offer for landing the tip of every `lane/NAME` branch that is checked out in a worktree of the repository, has a report without an ending line, got its last commit within `claim_lapse_hours` and ticks a task that is open on `origin/main`. It SHALL ship the commit by its id, SHALL read the commit and never the lane's work tree, and SHALL leave the branch, the worktree and the report of the lane unchanged. It SHALL offer one tip once, whatever the outcome, and SHALL neither relaunch the lane nor open an item for it.

#### Scenario: a working lane's ticked commit lands and the lane works on {#coding-loop/FR-12414/S1}
- **GIVEN** a working lane whose tip ticks a task and whose work tree holds a file that is not committed
- **WHEN** the steward passes twice
- **THEN** the tip is shipped once by its commit id, and the branch, the file and the report are unchanged

#### Scenario: a refused tip waits for the lane's next commit {#coding-loop/FR-12414/S2}
- **GIVEN** a working lane whose tip conflicts with `main`
- **WHEN** the steward passes twice, and once more after the lane's next commit
- **THEN** the first tip is offered once and the next tip once, with no relaunch, no item and no line in the report

#### Scenario: nothing finished is not offered {#coding-loop/FR-12414/S3}
- **GIVEN** a working lane without a newly ticked task, a lane whose report ended, and a branch no worktree holds
- **WHEN** the steward passes
- **THEN** nothing is shipped
