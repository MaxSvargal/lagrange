## ADDED Requirements

### Requirement: `coding-loop/FR-1608` - a gate red that says it is on the base branch is answered by a base merge and one rerun

When a run's gate fails and its log says a row was raised on the base branch, the runner SHALL merge the base as a published ref (`coding-loop/FR-1606`) and rerun the gate once. A second red with the same text SHALL park the run with an ask that says the base was merged.

#### Scenario: a base red clears after the merge {#coding-loop/FR-1608/S1}
- **GIVEN** a gate whose first run fails with a baseline row raised on the base branch and whose rerun passes after the base merge
- **WHEN** the runner reads the first red
- **THEN** it merges `origin/main`, reruns once and the run proceeds with no ask

#### Scenario: a repeated base red parks {#coding-loop/FR-1608/S2}
- **GIVEN** a gate that fails twice with the same base text
- **WHEN** the runner reads the second red
- **THEN** the run parks and the ask says the base was merged and the red stayed

### Requirement: `coding-loop/FR-1609` - a gate red for lack of database connections is rerun after a wait

When a run's gate fails with a log line that no connection is free, the runner SHALL wait as the load waits do and rerun the gate, up to the limit of those waits, before it parks. The park SHALL name the step, or say that none was named and quote the log line.

#### Scenario: a connection red reruns {#coding-loop/FR-1609/S1}
- **GIVEN** a gate that fails once with "free 0 of 200 connections" and then passes
- **WHEN** the runner reads the red
- **THEN** it waits, reruns, and the run proceeds with no ask
