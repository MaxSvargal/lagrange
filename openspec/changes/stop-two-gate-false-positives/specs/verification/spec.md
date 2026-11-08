## MODIFIED Requirements

### Requirement: `verification/FR-1002` — a diff that weakens tests is refused

The `Gatehouse.SourceRules.TestIntegrity` rule SHALL refuse, for an agent
actor, a diff whose test files lose more lines matching the assertion
pattern than they gain, and a diff that changes an existing test file while
no implementation file changes: no file under a `lib/` directory, none under the repository's `.githooks/` directory, and none under a `priv/` directory outside its `test*` and `fixtures` entries. For any other actor it SHALL report the same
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

#### Scenario: a priv file changes with its test {#verification/FR-1002/S4}
- **WHEN** an agent's diff changes an existing test file and a file under `priv/`, and no file under `lib/`
- **THEN** the step finds nothing

#### Scenario: no implementation file changes {#verification/FR-1002/S5}
- **WHEN** an agent's diff changes an existing test file and only documents and `priv/` test or fixture files
- **THEN** the step blocks and its finding names the test file

#### Scenario: a hook file changes with its test {#verification/FR-1002/S6}
- **WHEN** an agent's diff changes an existing test file and a file under `.githooks/`, and no file under `lib/`
- **THEN** the step finds nothing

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
`base:` setting, else `main`. When the base ref has an upstream (`REF@{upstream}`) that contains it, the diff SHALL start from where HEAD left that upstream, so commits that landed upstream while the local ref stayed behind are not the work's. When the current branch is the base branch,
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

#### Scenario: a base behind its upstream {#verification/FR-1003/S6}
- **GIVEN** a local `main` behind its upstream, and a branch cut from the upstream
- **WHEN** the branch adds one file and a diff check runs against `main`
- **THEN** the check sees only that file, not the commits the upstream gained after `main`
