## ADDED Requirements

### Requirement: `verification/FR-1594` - a baseline row that does not parse is reported with its file and line

A row of the `memory:` baseline whose values are not exactly one non-negative integer after its key SHALL be a finding `malformed_row` that names the file, the line, the key and the values it could not read. A well-formed file SHALL produce no such finding.

#### Scenario: a row with a free comment is named {#verification/FR-1594/S1}
- **GIVEN** a memory baseline whose `registries` row ends in `# change: x; measured 56 MB on 178`
- **WHEN** the dead-paths check reads the baseline
- **THEN** it reports `malformed_row` at that line with the key `registries`

#### Scenario: a well-formed baseline reports nothing {#verification/FR-1594/S2}
- **GIVEN** a memory baseline whose rows are a key, a tab and an integer, some with a `# change:` note
- **WHEN** the dead-paths check reads the baseline
- **THEN** it reports no `malformed_row`

### Requirement: `verification/FR-1595` - a memory check names a step that has no row

When the memory hold runs over the results of a gate, each measured step with no baseline row SHALL be named in the gate summary as having no memory row. The step SHALL stay unheld, as before.

#### Scenario: a measured step with no row is named {#verification/FR-1595/S1}
- **GIVEN** results for a step `registries` and an accepted map without `registries`
- **WHEN** the memory hold runs
- **THEN** the summary names `registries has no memory row` and the step's status is unchanged

#### Scenario: a step with a row is not named {#verification/FR-1595/S2}
- **GIVEN** results for a step whose row is in the accepted map
- **WHEN** the memory hold runs
- **THEN** no `has no memory row` line is produced
