## MODIFIED Requirements

### Requirement: `verification/FR-1002` — a diff that weakens tests is refused

The `Gatehouse.SourceRules.TestIntegrity` rule SHALL refuse, for an agent
actor, a diff whose test files lose more lines matching the assertion
pattern than they gain, and a diff that changes an existing test file while
no implementation file changes: no file under a `lib/` directory, none under the repository's `.githooks/` directory, and none under a `priv/` directory outside its `test*` and `fixtures` entries. For any other actor it SHALL report the same
findings and end the step `warned`. During a merge of the base, the diff
SHALL start from the base's side (`verification/FR-1003`): a test file
equal to it is no change, and every hunk that differs from it SHALL count.
An existing test file whose diff only adds blank lines and lines keying a
test by a `tests: [key_tags:]` or `scenario_tags:` tag, its value a string
or a list of strings, SHALL be no change of a test.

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

#### Scenario: the base's own rewrite in a merge {#verification/FR-1002/S7}
- **GIVEN** a work branch with a `lib/` commit, and `main` with a commit that removes three assertion lines from a test file and adds one
- **WHEN** the agent merges `main` into the work without committing and the step runs
- **THEN** the step finds nothing

#### Scenario: an assertion the merge drops {#verification/FR-1002/S8}
- **GIVEN** the merge of S7 in progress
- **WHEN** the agent also removes one assertion line that `main`'s side keeps
- **THEN** the step blocks and its finding names the file, one line removed and none added


#### Scenario: a test keyed by a scenario tag {#verification/FR-1002/S11}
- **WHEN** an agent commits a diff that only adds `@tag scenario:` and `@tag subject:` lines to an existing test file, and no file under `lib/`
- **THEN** the step finds nothing

#### Scenario: a tag that is no key {#verification/FR-1002/S12}
- **WHEN** an agent's committed diff adds a key tag with `@tag :skip`, or a tag that is no key, or a key tag beside a changed test line, and no file under `lib/`
- **THEN** the step blocks and its finding names the test file
