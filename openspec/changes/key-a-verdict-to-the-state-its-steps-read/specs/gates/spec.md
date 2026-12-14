## ADDED Requirements

### Requirement: `gates/FR-1593` - a red from worktree-only state is not the tree's verdict

A gate step SHALL declare whether it reads state outside the staged tree (`reads: :worktree`). When every failed step of a run is such a step, the recorded verdict SHALL carry `scope: worktree`, and `Gatehouse.CommitGate` SHALL not refuse a commit on it, but run the gate again. A verdict with a failed step that reads the tree alone SHALL stand for that tree.

#### Scenario: a worktree-state red does not stick {#gates/FR-1593/S1}
- **GIVEN** a recorded red whose only failed step reads worktree state, and the state since fixed
- **WHEN** `CommitGate` judges a commit of the same tree
- **THEN** it runs the gate again and the commit passes when the gate is green

#### Scenario: a tree red still sticks {#gates/FR-1593/S2}
- **GIVEN** a recorded red whose failed step reads the tree alone
- **WHEN** `CommitGate` judges a commit of the same tree
- **THEN** it refuses at once, naming the recorded red
