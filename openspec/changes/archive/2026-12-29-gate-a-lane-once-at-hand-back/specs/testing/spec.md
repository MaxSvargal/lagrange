## ADDED Requirements

### Requirement: `testing/FR-2063` - a lane's task commit is not graded

On a lane branch, a branch other than the base `mix gatehouse.base --ref` prints, a `git commit` made with no `GATEHOUSE_ACTOR` SHALL start no background precommit (`testing/FR-1033`) and SHALL NOT be refused because the commit it builds on holds a red precommit verdict. The `readonly` and `test_integrity` guards SHALL still run before it. On the base branch, on a detached HEAD, and where the base cannot be read, the commit SHALL be graded as `testing/FR-1033` states.

#### Scenario: a lane commit starts no gate {#testing/FR-2063/S1}
- **GIVEN** a fixture checkout with the plugin's hooks on branch `lane/x`, base `main`
- **WHEN** a session with no `GATEHOUSE_ACTOR` commits
- **THEN** the commit is made and no precommit run starts or is queued for it

#### Scenario: a red parent does not refuse a lane commit {#testing/FR-2063/S2}
- **GIVEN** the checkout of S1 whose last commit's recorded verdict is red
- **WHEN** the session commits again
- **THEN** the commit is made

#### Scenario: a guard still runs on a lane {#testing/FR-2063/S3}
- **GIVEN** the checkout of S1 and a staged edit to a file a `readonly` row protects
- **WHEN** the session commits
- **THEN** no commit is made and the refusal names the file and `readonly`

#### Scenario: the base branch is graded as before {#testing/FR-2063/S4}
- **GIVEN** the checkout of S1 on `main` whose last commit's verdict is red
- **WHEN** the session commits
- **THEN** the commit is made and the hook's warning names the red commit and its failed step

### Requirement: `testing/FR-2064` - an agent's or the runner's lane commit runs only the guards

With `GATEHOUSE_ACTOR=agent` or `runner` on a lane branch, the `pre-commit` hook SHALL run the `readonly` and `test_integrity` steps on the commit and no other step, SHALL record no verdict, and SHALL make the commit when both pass. With `GATEHOUSE_ACTOR=orchestrator`, or on the base branch, `testing/FR-1344` holds unchanged.

#### Scenario: a subagent's lane commit runs two guards {#testing/FR-2064/S1}
- **GIVEN** a fixture checkout with the gatehouse hooks on branch `lane/x`, base `main`
- **WHEN** `git commit` runs with `GATEHOUSE_ACTOR=agent`
- **THEN** the commit is made, `readonly` and `test_integrity` ran, `gatehouse.run` did not and no verdict is recorded

#### Scenario: a guard refuses it {#testing/FR-2064/S2}
- **GIVEN** the checkout of S1 whose `readonly` step fails
- **WHEN** `git commit` runs with `GATEHOUSE_ACTOR=agent`
- **THEN** no commit is made and the output names the step

#### Scenario: the orchestrator's commit is still the gate {#testing/FR-2064/S3}
- **GIVEN** the checkout of S1
- **WHEN** `git commit` runs with `GATEHOUSE_ACTOR=orchestrator`
- **THEN** `gatehouse.run precommit --tree` runs

### Requirement: `testing/FR-2065` - a lane ends with one green precommit

The lane protocol SHALL tell an agent in a lane to run one `mix precommit` on the branch head once its tasks are committed, fix every finding in one pass and commit once more; and `mix gatehouse.lane.push` SHALL refuse a head with no green precommit verdict, as it does today.

#### Scenario: the protocol names the one gate {#testing/FR-2065/S1}
- **GIVEN** the lane protocol skill
- **WHEN** it is read for the gate rules
- **THEN** it says a task commit runs no gate and the lane ends with one `mix precommit` on the head
