## ADDED Requirements

### Requirement: `testing/FR-1611` - whole-tree checks run on every selection of the apps a diff touches

A test file that carries `@moduletag :tree_check`, or whose closure holds a wildcard literal over a test or source tree, SHALL be selected by every affected selection whose diff touches its app, with the cause `tree check`, whatever its closure holds. A diff that adds or removes a file matching a wildcard literal a test reads SHALL select that test.

#### Scenario: a new async test file selects the tree check {#testing/FR-1611/S1}
- **GIVEN** an app with a tree check that reads `**/*_test.exs`, a scan cache from before, and a diff that adds only `test/b_test.exs`
- **WHEN** the affected selection runs since the base
- **THEN** the tree check is selected with the cause `tree check`

#### Scenario: an untouched app's tree check is not selected {#testing/FR-1611/S2}
- **GIVEN** two apps each with a tree check and a diff that touches only the first
- **WHEN** the affected selection runs
- **THEN** the first app's tree check is selected and the second's is not
