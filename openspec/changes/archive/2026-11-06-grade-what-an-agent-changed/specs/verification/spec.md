## ADDED Requirements

Reason (`testing/FR-931`): an agent's diff can pass a gate by changing what
the gate checks, and no gate step compares those changes with the base.

### Requirement: `verification/FR-1002` — a diff that weakens tests is refused

The `Gatehouse.SourceRules.TestIntegrity` rule SHALL refuse, for an agent
actor, a diff whose test files lose more lines matching the assertion
pattern than they gain, and a diff that changes an existing test file while
no file under `lib/` changes. For any other actor it SHALL report the same
findings and end the step `warned`.

#### Scenario: assertions removed {#verification/FR-1002/S1}
- **WHEN** an agent's diff removes three `assert` lines from a test file and adds one
- **THEN** the step blocks and its finding names the file and both counts

#### Scenario: a test rewritten alone {#verification/FR-1002/S2}
- **WHEN** an agent's diff changes an existing test file and no file under `lib/`
- **THEN** the step blocks and its finding names the test file

#### Scenario: a person's diff {#verification/FR-1002/S3}
- **WHEN** the same diff is committed with `GATEHOUSE_ACTOR` unset
- **THEN** the step reports the finding and ends `warned`

### Requirement: `verification/FR-1003` — an agent does not edit read-only paths

The `:readonly` step SHALL refuse, for an agent actor, a diff that adds,
changes or deletes a file matching a `readonly:` glob, and SHALL report it for
any other actor. `mix gatehouse.install` SHALL put `.gatehouse.exs` in
`readonly:`.

`GATEHOUSE_ACTOR` SHALL name the actor for every check that asks who is
committing: `agent` for an agent session's diff, `runner` for the loop's
own commits, and unset, or any other value, for a person. Other drafts
read these values from here.

The base ref this step and `verification/FR-1002` and `FR-1004` compare
against SHALL be `mix gatehouse.run --base REF` when given, else the
`base:` setting, else `main`. When the current branch is the base branch,
or HEAD is detached at the base commit, the read-only, task-ledger and
test-integrity steps SHALL end `skipped` and say why. A named branch at
the base commit SHALL be checked.

#### Scenario: the gate config {#verification/FR-1003/S1}
- **WHEN** an agent's diff changes `.gatehouse.exs`
- **THEN** the step blocks and names the path and the glob it matched

#### Scenario: no setting {#verification/FR-1003/S2}
- **WHEN** `readonly:` is absent and the install has not run
- **THEN** the step finds nothing

#### Scenario: a configured base branch {#verification/FR-1003/S3}
- **GIVEN** `base: "develop"`, and a branch cut from `develop` that is behind `main`
- **WHEN** an agent's diff on that branch changes a `readonly:` file that `develop` and `main` hold differently
- **THEN** the step compares against `develop`, blocks, and names `develop` as the base

#### Scenario: the base branch itself {#verification/FR-1003/S5}
- **GIVEN** `base: "develop"` and the current branch `develop`
- **WHEN** an agent stages a change to a `readonly:` file and the gate runs
- **THEN** the read-only, task-ledger and test-integrity steps end `skipped`, each saying the branch is the base

### Requirement: `verification/FR-1004` — a change's task list keeps its tasks

The `Gatehouse.OpenSpec.TaskLedger` check SHALL refuse, for an agent actor,
a change whose `tasks.md` lost a task or changed a task's text since the
base ref, and a task ticked in the diff without each line
`tick_requires:` names.

#### Scenario: a task deleted {#verification/FR-1004/S1}
- **WHEN** an agent's diff removes task 2.3 from a change's `tasks.md`
- **THEN** the check blocks and names the change and the task

#### Scenario: a tick without its evidence {#verification/FR-1004/S2}
- **WHEN** `tick_requires:` names `Caught-by:` and an agent's diff ticks a task with no such line
- **THEN** the check blocks and names the task and the missing line

### Requirement: `verification/FR-1005` — a gate run names its base and prints its results

`mix gatehouse.run GATE --base REF` SHALL run GATE with REF as the base
ref of `verification/FR-1003`. `--json` SHALL print one JSON line per step
result, as each lands, holding the step's name, its status, its findings
(file, line, message) and the step's fix.

#### Scenario: a named base {#verification/FR-1005/S1}
- **GIVEN** `base: "develop"`
- **WHEN** `mix gatehouse.run precommit --base release` runs
- **THEN** the read-only step compares against `release`

#### Scenario: results as JSON {#verification/FR-1005/S2}
- **WHEN** `mix gatehouse.run precommit --json` runs and `format` fails
- **THEN** one JSON line names `format` with status `failed`, each finding's file, line and message, and the step's fix
