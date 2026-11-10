## ADDED Requirements

### Requirement: `coding-loop/FR-253` - the runner brings a moved base into the loop branch

Before a task's turn and before an answer's turn (`coding-loop/FR-005`),
the runner SHALL fetch the remote the loop's base names, and when the base
holds commits the checked-out loop branch lacks and the worktree is clean,
SHALL merge the base into the branch as the runner (`coding-loop/FR-007`)
and record a `base_merged` event naming the base, its commit and the
branch's head before and after. An answer's kept diff SHALL go back on the
tree on top of the merged branch. When the merge or the kept diff
conflicts, the runner SHALL leave HEAD and the tree as they were before the
merge, record a `base_conflict` event with the conflicting paths, and park
the task with an ask naming those paths; the kept diff SHALL stay under its
ref. When the base holds no commit the branch lacks, the runner SHALL
neither merge nor record. The coder's stop rule SHALL say that the runner
merges the base, so the coder makes no merge of its own.

#### Scenario: a base moved during a task is merged before the next turn {#coding-loop/FR-253/S1}
- **GIVEN** a change with two tasks and a commit landed on the base during the first task's turn
- **WHEN** the runner starts the second task
- **THEN** the landed file is in the worktree when the second turn starts, one `base_merged` event names the landed commit, the branch holds it, and every coder prompt says the runner merges the base

#### Scenario: a base moved while a task waited is merged before the answer's turn {#coding-loop/FR-253/S2}
- **GIVEN** a task parked on a change request with a kept diff, and a commit landed on the base afterwards
- **WHEN** the person answers the task
- **THEN** the answer's turn sees the landed file and the kept diff, and one `base_merged` event names the landed commit

#### Scenario: a conflict parks the task with its paths, the tree unchanged {#coding-loop/FR-253/S3}
- **GIVEN** a base commit that changes a file the loop branch or a parked task's kept diff changes too
- **WHEN** the runner starts the next task, or the person answers the parked task
- **THEN** the task waits with an ask naming the file, a `base_conflict` event lists it, no coder turn runs, HEAD is the head before the merge, the tree is clean with no merge in progress, and the kept diff is still under its ref

#### Scenario: an unchanged base is not merged {#coding-loop/FR-253/S4}
- **GIVEN** a change with two tasks and no commit landed on the base
- **WHEN** the loop runs both tasks
- **THEN** no `base_merged` or `base_conflict` event is recorded and the branch holds no merge commit
