## ADDED Requirements

### Requirement: `coding-loop/FR-1646` - a runner gate whose steps change a tracked file is red and names the file

The runner SHALL take the worktree's tree before a task gate starts and after it ends. When the two differ, the check SHALL be red with the finding `gate changed tracked files:` followed by the changed paths, its verdict SHALL NOT be reused for the task commit, and the check's tree SHALL be the tree taken before the gate.

#### Scenario: a step that formats a file turns the check red {#coding-loop/FR-1646/S1}
- **GIVEN** a run whose stub gate passes and rewrites the tracked file `lib/a.ex` while it runs
- **WHEN** the runner gates the turn
- **THEN** the check is red, its finding names `lib/a.ex`, and no task commit is made

#### Scenario: a gate that writes only ignored files is judged as before {#coding-loop/FR-1646/S2}
- **GIVEN** a stub gate that passes and writes only `_build/x`, an ignored path
- **WHEN** the runner gates the turn
- **THEN** the check is green and its tree is the tree from before the gate
