## ADDED Requirements

### Requirement: `coding-loop/FR-1601` - the runner's gate judges the tree its commit records

The runner SHALL write everything a task commit records before the gate whose verdict that commit relies on. For a turn whose closing note closes the task (a valid note that is not partial, in a task run that is neither a plan nor a repair), the runner SHALL tick the task in `tasks.md` before the gate. After the gate it SHALL write `tasks.md` back as it was, and the tick of the close SHALL then give a committed tree equal to the gated tree. A turn that does not close the task SHALL leave the task open in the worktree and in any ref the run keeps. The stable-part commit SHALL write its subtask line before its gate. A green verdict the gate recorded on that tree, locally or routed to a seat (`coding-loop/FR-723`), SHALL be found by the commit's `pre-commit` hook under the same-tree rule of `testing/FR-1113`. No hook guard changes.

#### Scenario: a closing turn's gate judges the committed tree {#coding-loop/FR-1601/S1}
- **GIVEN** a task whose turn ends with a closing note, a gate that records its green verdict on the tree it judged, and a `pre-commit` hook that passes only a tree holding a green verdict
- **WHEN** the runner gates and commits the task
- **THEN** the gated tree ticks the task, the committed tree equals the gated tree, and the hook passes the commit

#### Scenario: a turn that does not close keeps the task open {#coding-loop/FR-1601/S2}
- **GIVEN** a task whose turn ends with a closing note and a gate that ends `environment`
- **WHEN** the runner parks the run
- **THEN** the kept ref and the worktree hold the task unticked

#### Scenario: a stable part's gate judges the committed tree {#coding-loop/FR-1601/S3}
- **GIVEN** a partial note that names a stable file
- **WHEN** the runner gates and commits the stable part
- **THEN** the stable-part commit's tree equals a tree its gate judged, the subtask line included
