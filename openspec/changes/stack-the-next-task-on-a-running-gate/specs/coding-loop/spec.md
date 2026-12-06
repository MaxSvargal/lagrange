## ADDED Requirements

### Requirement: `coding-loop/FR-2064` - a loop codes the next independent task while its last commit is gated

While a task's commit waits on its gate verdict, the runner SHALL start, on top of that commit, the next ready task of
the same change, in the order of `coding-loop/FR-2062`, whose card (`spec-process/FR-003`) writes no path or resource
the gated task writes or reads and reads none it writes. At most two commits of one loop SHALL wait on gates at once;
with two waiting, the loop SHALL start no further task. A task with no such independent successor SHALL wait as
today.

#### Scenario: an independent task is stacked {#coding-loop/FR-2064/S1}
- **GIVEN** task `1.1` writing `lib/a.ex` committed and gating, and ready task `1.2` writing `lib/b.ex` and reading `lib/c.ex`
- **WHEN** the runner reaches the boundary
- **THEN** it starts `1.2` on top of `1.1`'s commit without waiting for the verdict

#### Scenario: a task that reads the gated write waits {#coding-loop/FR-2064/S2}
- **GIVEN** the gated `1.1` of S1 and ready task `1.2` reading `lib/a.ex`
- **WHEN** the runner reaches the boundary
- **THEN** it starts nothing until `1.1`'s verdict

#### Scenario: the depth is two {#coding-loop/FR-2064/S3}
- **GIVEN** `1.1` and `1.2` committed and both gating, and an independent ready task `1.3`
- **WHEN** the runner reaches the boundary
- **THEN** it starts nothing until one verdict arrives

### Requirement: `coding-loop/FR-2065` - a red under a stack is fixed first and the stack rebases onto the fix

When a gated commit's verdict is red, the runner SHALL run that task's fix round before any stacked task, then rebase
the stacked commits onto the fixed commit and gate each again. A stacked task whose rebase conflicts SHALL return to
open with its diff kept at `refs/lagrange/stacked/CHANGE/TASK`, its next prompt SHALL name that ref, and it SHALL not
count as a park. A change SHALL land only up to its highest green commit whose every ancestor on the branch is green.

#### Scenario: the stack rebases onto the fix {#coding-loop/FR-2065/S1}
- **GIVEN** `1.1` red with `1.2` stacked and green on it
- **WHEN** the fix round commits a fix of `1.1`
- **THEN** `1.2` is rebased onto the fix and gated again, and neither lands before `1.1`'s fix is green

#### Scenario: a conflicting rebase returns the task with its work {#coding-loop/FR-2065/S2}
- **GIVEN** `1.1` red with `1.2` stacked, and a fix of `1.1` that conflicts with `1.2`'s diff
- **WHEN** the runner rebases
- **THEN** `1.2` is open again, its diff is at `refs/lagrange/stacked/c/1.2`, no park is recorded, and its next prompt names the ref

#### Scenario: a green stacked commit waits for its base {#coding-loop/FR-2065/S3}
- **GIVEN** `1.1` gating and `1.2` stacked with a green verdict
- **WHEN** the change would land
- **THEN** nothing lands until `1.1` is green
