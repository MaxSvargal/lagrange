## ADDED Requirements

### Requirement: `gates/FR-2002` - no flag outlives its change

The precommit SHALL have an `unfinished_flag` step that reports, with file and
line, each call of `Lagrange.Unfinished.shown?/1` whose argument is not a
string literal, or names a change that is archived or absent from
`openspec/changes`. Its fix SHALL say to delete the read and keep the shown
branch. The step SHALL skip when the diff touches no `.ex`, `.exs` or `.heex`
file and no change directory.

#### Scenario: an archived change's flag {#gates/FR-2002/S1}
- **GIVEN** a call `shown?("build-report-engine")` and that change archived
- **WHEN** the step runs
- **THEN** it is red naming the file and line; with the change open it is green

#### Scenario: a computed id {#gates/FR-2002/S2}
- **GIVEN** a call `shown?(name)`
- **WHEN** the step runs
- **THEN** it is red naming the file and line
