## ADDED Requirements

### Requirement: `coding-loop/FR-2026` - a task ends at its commit and its check runs off the slot

After a coder's turn, the loop SHALL commit the task, push the run's branch to the mirror, record the task `closed`, and start the next open task in the same slot without waiting for any check. The task's check (`coding-loop/FR-003`) SHALL run against that commit outside the slot and SHALL record its verdict on the commit. A slot SHALL NOT wait for a check, a rerun, a heavy run or a build lock.

#### Scenario: the next task starts before the check answers {#coding-loop/FR-2026/S1}
- **GIVEN** a change with tasks 1.1 and 1.2 and a gate that has not answered
- **WHEN** the coder's turn for 1.1 ends
- **THEN** 1.1's commit is on the mirror, 1.1 is `closed`, and the turn for 1.2 starts in the same slot while 1.1's check still runs

### Requirement: `coding-loop/FR-2027` - a red verdict on a task commit is fixed forward or reverted

A red verdict on a task commit SHALL add a fix task at the head of that commit's change, carrying the blocking findings (`verification/FR-1005`); the change's next turn SHALL take it. When two fix tasks for the same commit end red, the loop SHALL revert the commit on the run's branch with a new commit and reopen the task. A red verdict SHALL NOT stop a turn of any other change. A red the gate classes as the harness's, not the agent's, SHALL be rerun on check capacity and SHALL neither park a run nor open an ask; an open ask on a task commit SHALL close when a later commit of the same change gets a green verdict.

#### Scenario: a red verdict becomes the next task {#coding-loop/FR-2027/S1}
- **GIVEN** a running change whose task 1.1 commit gets a red verdict on `source_rules` while 1.2 is being coded
- **WHEN** 1.2's turn ends
- **THEN** the next turn is a fix task for 1.1 naming the `source_rules` finding

#### Scenario: two red fixes revert the commit {#coding-loop/FR-2027/S2}
- **GIVEN** task 1.1's commit and two fix tasks for it, both red
- **WHEN** the second fix's verdict arrives
- **THEN** the branch holds a revert commit of 1.1, the original commit is still in its history, and 1.1 is open again

#### Scenario: a harness red asks no one {#coding-loop/FR-2027/S3}
- **GIVEN** task 1.1's commit with an open harness:network ask, and task 1.2's commit of the same change
- **WHEN** 1.1's rerun or 1.2's check is green
- **THEN** no run is parked, and the ask on 1.1 is closed with the green verdict named

### Requirement: `coding-loop/FR-2028` - no slot checks its base before the first task

The loop SHALL NOT run a gate on the base tree before a run's first task or after the base changes. The base's verdict SHALL be the one the train records for it.

#### Scenario: the first turn starts with no gate run {#coding-loop/FR-2028/S1}
- **GIVEN** a prepared slot on a base with no recorded verdict
- **WHEN** the run starts
- **THEN** the first coder turn starts and no gate ran in the slot before it

## MODIFIED Requirements

### Requirement: `coding-loop/FR-003` — the runner grades the coder's work

After each coder turn the run's check SHALL run `mix gatehouse.run GATE
--base BASE --json` against the task's commit, outside the run's slot
(`coding-loop/FR-2026`), with `GATEHOUSE_ACTOR=agent`, where GATE is
`loop: [gate:]` (default `precommit`) and BASE the run's base, and SHALL
carry to the coder, as a fix task (`coding-loop/FR-2027`), only each
blocking finding's file, line and message and its step's fix, read from
the JSON lines `--json` prints (`verification/FR-1005`).

#### Scenario: a failing step {#coding-loop/FR-003/S1}
- **WHEN** the coder's diff fails `mix format --check-formatted`
- **THEN** the repair's input names the file and the fix, and the coder never saw the gate's command line

#### Scenario: a weakened test {#coding-loop/FR-003/S2}
- **WHEN** the coder's diff removes assertions (`verification/FR-1002`)
- **THEN** the check fails and the run's outcome, if it ends there, is refused for gaming
