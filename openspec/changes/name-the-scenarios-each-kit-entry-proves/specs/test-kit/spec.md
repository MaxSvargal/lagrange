## ADDED Requirements

### Requirement: `test-kit/FR-003` - the kit's surface table names the ids each entry's example proves

The test kit README's surface table SHALL carry, for each entry, the
scenario and requirement ids its example tests are keyed by, generated
with the rest of the table, or `none` when the example holds no such key.
The kit surface check SHALL fail, naming the entry, when a committed cell
differs from the generated one.

#### Scenario: an entry's example names its proof {#test-kit/FR-003/S1}
- **GIVEN** a kit entry whose example test is keyed by `testing/FR-296/S1` and `testing/FR-296/S2/a-case`
- **WHEN** the README table is written
- **THEN** the entry's cell lists `testing/FR-296/S1` and `testing/FR-296/S2`, once each

#### Scenario: a stale cell fails {#test-kit/FR-003/S2}
- **GIVEN** a README whose cell for an entry names an id its example no longer keys
- **WHEN** the kit surface check runs
- **THEN** it fails naming the entry
