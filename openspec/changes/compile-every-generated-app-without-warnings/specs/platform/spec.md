## ADDED Requirements

### Requirement: `platform/FR-233` - every application the generator offers compiles without a warning from its own files

For each fixture plan covering the generator's items and entity scopes,
an application generated from it SHALL compile with
`--warnings-as-errors` with no warning from a file the generator wrote.
A check SHALL fail naming the plan, the file and the line when one does,
and SHALL NOT fail on a warning that comes only from a dependency.

#### Scenario: an accounts application compiles clean {#platform/FR-233/S1}
- **GIVEN** the fixture plan with accounts, a visitor entity that follows the account, and its create, update and delete operations
- **WHEN** the check generates and compiles it
- **THEN** the compile exits 0

#### Scenario: an account-only entity compiles clean {#platform/FR-233/S2}
- **GIVEN** the fixture plan whose entity is kept by signed-in accounts only
- **WHEN** the check generates and compiles it
- **THEN** the compile exits 0

#### Scenario: a generator warning names its place {#platform/FR-233/S3}
- **GIVEN** recorded compiler output with one warning in `lib/shop_web/forms/edit_task.ex` line 12 and one in `deps/foo/lib/foo.ex`
- **WHEN** the check reads it
- **THEN** it fails naming the plan, `lib/shop_web/forms/edit_task.ex` and line 12, and does not name the dependency

#### Scenario: a dependency warning alone passes {#platform/FR-233/S4}
- **GIVEN** recorded compiler output whose only warning is in `deps/foo/lib/foo.ex`
- **WHEN** the check reads it
- **THEN** it passes and prints the warning
