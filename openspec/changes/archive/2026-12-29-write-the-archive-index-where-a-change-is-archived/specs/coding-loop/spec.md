## ADDED Requirements

### Requirement: `coding-loop/FR-464` - a dependency archived without its index row is satisfied

The watch SHALL count a dependency as archived when its name is a row of `INDEX.tsv` or when the archive holds a directory for it (the directory name less its `YYYY-MM-DD-` prefix). A change whose every dependency is archived by either test SHALL start as the start rule of `coding-loop/FR-016` says, and SHALL NOT be reported as naming no change.

#### Scenario: a directory without a row {#coding-loop/FR-464/S1}
- **GIVEN** change `B` approved and planned, depending on `A`, an archive directory `2026-11-14-A` and an `INDEX.tsv` with no row for `A`
- **WHEN** the watch ticks
- **THEN** a loop starts for `B` and no row of the tick names `A` as naming no change

#### Scenario: no directory and no row {#coding-loop/FR-464/S2}
- **GIVEN** the same `B` and no directory or row for `A`
- **WHEN** the watch ticks
- **THEN** `B` does not start and the tick names `A` as naming no change
