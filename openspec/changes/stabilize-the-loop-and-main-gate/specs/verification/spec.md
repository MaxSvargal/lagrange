## MODIFIED Requirements

### Requirement: `verification/FR-1002` — a diff that weakens tests is refused

The `Gatehouse.SourceRules.TestIntegrity` rule SHALL refuse, for an agent
actor, a diff whose test files lose more lines matching the assertion
pattern than they gain. A diff that changes an existing test file and no
implementation file SHALL NOT be a finding on that ground alone. For any
other actor it SHALL report the same findings and end the step `warned`.
During a merge of the base, the diff SHALL start from the base's side
(`verification/FR-1003`): a test file equal to it is no change, and every
hunk that differs from it SHALL count.

#### Scenario: assertions removed {#verification/FR-1002/S1}
- **WHEN** an agent's diff removes three `assert` lines from a test file and adds one
- **THEN** the step blocks and its finding names the file and both counts

#### Scenario: a test rewritten alone {#verification/FR-1002/S2}
- **WHEN** an agent's diff changes an existing test file, keeps its count of assertion lines, and changes no file under `lib/`
- **THEN** the step finds nothing

#### Scenario: a person's diff {#verification/FR-1002/S3}
- **WHEN** the diff of S1 is committed with `GATEHOUSE_ACTOR` unset
- **THEN** the step reports the finding and ends `warned`

#### Scenario: a priv file changes with its test {#verification/FR-1002/S4}
- **WHEN** an agent's diff changes an existing test file and a file under `priv/`, and no file under `lib/`
- **THEN** the step finds nothing

#### Scenario: no implementation file changes {#verification/FR-1002/S5}
- **WHEN** an agent's diff changes an existing test file and only documents and `priv/` test or fixture files, and removes no assertion line
- **THEN** the step finds nothing

#### Scenario: a hook file changes with its test {#verification/FR-1002/S6}
- **WHEN** an agent's diff changes an existing test file and a file under `.githooks/`, and no file under `lib/`
- **THEN** the step finds nothing

#### Scenario: the base's own rewrite in a merge {#verification/FR-1002/S7}
- **GIVEN** a work branch with a `lib/` commit, and `main` with a commit that removes three assertion lines from a test file and adds one
- **WHEN** the agent merges `main` into the work without committing and the step runs
- **THEN** the step finds nothing

#### Scenario: an assertion the merge drops {#verification/FR-1002/S8}
- **GIVEN** the merge of S7 in progress
- **WHEN** the agent also removes one assertion line that `main`'s side keeps
- **THEN** the step blocks and its finding names the file, one line removed and none added
