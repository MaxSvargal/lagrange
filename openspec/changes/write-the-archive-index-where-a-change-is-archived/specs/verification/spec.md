## ADDED Requirements

### Requirement: `verification/FR-1291` - the archive commit carries the archive index row

Every step that archives a change on a branch (`Lagrange.Loop.Finish.archive/2` and the landing reference's archive step) SHALL write `openspec/changes/archive/INDEX.tsv` with `mix gatehouse.openspec.archive_index --write` before it commits, so the commit that adds the archived directory holds its row. The process check SHALL fail a tree that has an archived directory with no row, naming the change and the command that writes the index.

#### Scenario: the loop's archive commit holds the row {#verification/FR-1291/S1}
- **GIVEN** a fixture repository with an index and a finished change `add-x`
- **WHEN** `Finish.archive/2` archives `add-x`
- **THEN** the commit it makes adds the directory `archive/DATE-add-x` and a row for `add-x` in `INDEX.tsv`, and `mix gatehouse.openspec.archive_index` exits 0

#### Scenario: an archive without its row is red on a product's tree {#verification/FR-1291/S2}
- **GIVEN** a product-shaped fixture with an index and a change archived by `openspec archive` with no index write
- **WHEN** `mix gatehouse.openspec.check` runs
- **THEN** it exits non-zero with a finding naming `add-x has no row` and `mix gatehouse.openspec.archive_index --write`
