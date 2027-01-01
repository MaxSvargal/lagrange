## ADDED Requirements

### Requirement: `coding-loop/FR-12501` - a change starts again from the branch gc kept

Where the watch starts a change again from the branch of an earlier run and that branch is gone while `refs/loop-attic/<branch>` holds it, the watch SHALL start from the newest such attic ref.

#### Scenario: gc ran between the end and the start {#coding-loop/FR-12501/S1}
- **GIVEN** an orphaned run whose branch held a finished task commit, and a `gc` that moved the branch to the attic
- **WHEN** the watch ticks and the change runs
- **THEN** it starts from the attic ref and only the open task is done
