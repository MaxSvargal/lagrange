## ADDED Requirements

### Requirement: `verification/FR-1423` - a task text changed by a person's commit for that change passes the ledger

`task_ledger` (`verification/FR-1004`) SHALL accept a changed task text when
the last commit in the range from the base to `HEAD` that touched the change's
`tasks.md` is not a merge, carries the full person trailer set of
`verification/FR-1302` (`Approved-By: person`, `Approval-Rule: by-name` and a
non-empty `Person:`) and a `Change:` trailer naming that change, and the task's text in the working tree
equals its text in that commit. It SHALL still report a lost task, a tick
without its lines, and a text that differs from that commit. The accepted
commit SHALL be named once on the step's pass line.

#### Scenario: a person's rewrite on a lane {#verification/FR-1423/S1}
- **GIVEN** a lane whose last commit on `openspec/changes/C/tasks.md` rewrites task 2.2, with trailers `Approved-By: person`, `Approval-Rule: by-name`, `Person: P` and `Change: C`, and an agent actor
- **WHEN** `task_ledger` runs
- **THEN** it passes and its line names that commit

#### Scenario: the agent edits the text again {#verification/FR-1423/S2}
- **GIVEN** the lane of S1 and a later agent commit with no such trailers that changes the text of task 2.2 again
- **WHEN** `task_ledger` runs
- **THEN** it reports the change of task 2.2 and blocks

#### Scenario: the trailers name another change {#verification/FR-1423/S3}
- **GIVEN** a commit with the full person trailer set and `Change: D` that rewrites task 2.2 of change C
- **WHEN** `task_ledger` runs
- **THEN** it reports the change of task 2.2 of C

#### Scenario: a person's commit that loses a task {#verification/FR-1423/S4}
- **GIVEN** a commit with the full person trailer set and `Change: C` that deletes task 2.3 of C
- **WHEN** `task_ledger` runs
- **THEN** it reports that C lost task 2.3

#### Scenario: an uncommitted edit after the person's commit {#verification/FR-1423/S5}
- **GIVEN** the lane of S1 and a working tree whose task 2.2 differs from the person's commit
- **WHEN** `task_ledger` runs
- **THEN** it reports the change of task 2.2

#### Scenario: a commit with only Approved-By and Change is an agent edit {#verification/FR-1423/S6}
- **GIVEN** a commit that rewrites task 2.2 of C with `Approved-By: person` and `Change: C` and no `Approval-Rule` or `Person:` trailer, and an agent actor
- **WHEN** `task_ledger` runs
- **THEN** it reports the change of task 2.2 and blocks, as for an agent edit
