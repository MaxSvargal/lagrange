## ADDED Requirements

### Requirement: `testing/FR-1434` - a changed data file selects the tests that read it

When a gate selects tests by a diff, a changed or removed file under
`packages/*/priv/**` that is not a source of `tests.sources` SHALL select:
every test file holding a string literal that names the file or a directory
above it, relative to the project or to its package; and every test file
whose `# guards:` or `# protects:` header names the file or a directory
above it. A changed priv file that selects no test this way SHALL select
every test of its package. `--explain` SHALL name the cause as
`<path>: literal`, `<path>: header` or `<path>: package`. Files under
`priv/repo/migrations` SHALL keep the selection they have today. A priv file
SHALL NOT become a source, and its content SHALL NOT enter a test's key
unless it is selected.

#### Scenario: a shipped skill edit selects the plugin test {#testing/FR-1434/S1}
- **GIVEN** a test file with the header `# guards: priv/claude_plugin` in package `gatehouse_openspec`, and a diff that changes `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md`
- **WHEN** the tests the diff selects are listed with `--explain`
- **THEN** that test is selected with the cause `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md: header`

#### Scenario: a literal naming the directory selects its reader {#testing/FR-1434/S2}
- **GIVEN** a test whose only reference is the literal `"priv/fixtures/rules"` and a diff that changes `priv/fixtures/rules/a.yml` in the same package
- **WHEN** the tests the diff selects are listed
- **THEN** that test is selected with the cause `literal`, and a test of the package that does not name the directory is not

#### Scenario: an unread data file selects its package {#testing/FR-1434/S3}
- **GIVEN** a diff that changes a priv file no literal and no header names
- **WHEN** the tests the diff selects are listed
- **THEN** every test of that file's package is selected with the cause `package`, and no test of another package

### Requirement: `testing/FR-1435` - complexity blocks a worsened line in a package the diff touches

As a stated exception to `testing/FR-059`, the complexity step of
precommit and prepush SHALL fail on each line `mix gatehouse.limits --diff`
(`verification/FR-1149`) lists for a package with a changed file in the
diff, naming the package, the measure, the base figure and the new one, and
SHALL say that lowering the measure is the way out. A measure over its row
that the diff did not worsen, and every measure of a package the diff does
not touch, SHALL stay a reported finding that exits 0. The step SHALL write
no row and SHALL NOT read a raised row as a pass: a row raised in the same
diff SHALL be compared at the base. Every other ceiling of
`testing/FR-059` SHALL stay a report.

#### Scenario: a touched package that grows is refused {#testing/FR-1435/S1}
- **GIVEN** a package whose `modules_over_400` reads 9 at the base and a diff that adds a module of 450 lines to it
- **WHEN** precommit runs
- **THEN** the complexity step fails naming the package, `modules_over_400`, 9 and 10

#### Scenario: an old overflow the diff did not worsen is reported {#testing/FR-1435/S2}
- **GIVEN** a package whose `env_vars` reads 30 against a row of 2 at the base and a diff that changes one of its files without a new environment read
- **WHEN** precommit runs
- **THEN** the overflow is printed as a finding and the step passes

#### Scenario: an untouched package is not graded {#testing/FR-1435/S3}
- **GIVEN** a package over its rows that the diff does not touch
- **WHEN** prepush runs
- **THEN** its overflow is reported and the step passes

#### Scenario: a row raised in the diff does not clear it {#testing/FR-1435/S4}
- **GIVEN** the diff of S1 that also raises the package's `modules_over_400` row to 10
- **WHEN** precommit runs
- **THEN** the step fails as in S1
