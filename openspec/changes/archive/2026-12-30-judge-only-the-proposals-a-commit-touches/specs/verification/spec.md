## MODIFIED Requirements

### Requirement: `verification/FR-1305` - a change's citations are checked at commit

`mix precommit` SHALL run the citations check of `verification/FR-1018` and the forward review check of `verification/FR-1304` whenever the diff it judges holds a `proposal.md` or `design.md` of an open change, and SHALL skip both when it holds neither. It SHALL refuse only a finding of a change whose files the diff touches, by the rule of `verification/FR-9200`. When the diff cannot be read, every finding SHALL count.

#### Scenario: a broken citation fails the commit gate {#verification/FR-1305/S1}
- **GIVEN** a staged new change whose `design.md` cites a line past the end of a tracked file
- **WHEN** `mix precommit` runs
- **THEN** it fails at the citations step naming the citation

#### Scenario: a diff with no change documents skips both {#verification/FR-1305/S2}
- **GIVEN** a staged edit to one package source file only
- **WHEN** `mix precommit` runs
- **THEN** neither the citations check nor the forward review check runs

#### Scenario: another change's broken citation refuses nothing {#verification/FR-1305/S3}
- **GIVEN** a change on the base whose proposal cites a line past the end of a file, and a staged proposal of a second change with no finding
- **WHEN** `mix precommit` runs
- **THEN** the step passes, and when the diff cannot be read it fails naming the first change
