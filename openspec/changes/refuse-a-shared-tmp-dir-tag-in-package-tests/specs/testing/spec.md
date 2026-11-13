## ADDED Requirements

### Requirement: `testing/FR-1279` - a package test does not tag a plain `:tmp_dir`

The source rules SHALL report a `@tag`, `@moduletag` or `@describetag` whose
value is the bare atom `:tmp_dir` in a package's tests, naming the file, the
line and `tmp_dir: Gatehouse.Tests.TmpDir.run()` as the form to use. They SHALL
NOT report the keyword form.

#### Scenario: a plain tag is reported {#testing/FR-1279/S1}
- **GIVEN** a test file with `@moduletag :tmp_dir` on line 6
- **WHEN** the source rules run
- **THEN** they report that file and line 6 with the replacement form

#### Scenario: the run-scoped tag passes {#testing/FR-1279/S2}
- **GIVEN** a test file with `@tag tmp_dir: Gatehouse.Tests.TmpDir.run()`
- **WHEN** the source rules run
- **THEN** they report nothing for it

### Requirement: `testing/FR-1280` - the count of plain `:tmp_dir` tags only falls

A ratchet row SHALL hold the number of plain `:tmp_dir` tag lines, 147 when
recorded. A count above the row SHALL fail the gate, and a count below it SHALL
lower the row.

#### Scenario: a new plain tag raises the count {#testing/FR-1280/S1}
- **GIVEN** the row at 147 and 148 plain tags in the tree
- **WHEN** the gate runs
- **THEN** it fails naming the new line

#### Scenario: a migrated tag lowers the row {#testing/FR-1280/S2}
- **GIVEN** the row at 147 and 146 plain tags
- **WHEN** `mix fix` runs
- **THEN** the row reads 146
