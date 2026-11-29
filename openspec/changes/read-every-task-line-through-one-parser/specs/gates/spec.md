## ADDED Requirements

### Requirement: `gates/FR-079` - a task line is read by one parser that reports its indent and lead

`Gatehouse.OpenSpec.Tasks.line/1` SHALL return, for a line of `tasks.md` that opens a task, its box (`:open`, `:ticked` or `:in_progress`), its number or `nil`, its text, its indent as the count of leading spaces, and its lead as the part of the line before the text, so that the lead followed by the text is the line. `Gatehouse.OpenSpec.Tasks.parse/1` SHALL carry the same two keys on each task. The `gatehouse_openspec` modules that read task lines SHALL read them through this module.

#### Scenario: a top-level numbered task {#gates/FR-079/S1}
- **GIVEN** the line `- [x] 1.2 Write the test`
- **WHEN** `Tasks.line/1` reads it
- **THEN** it returns box `:ticked`, id `"1.2"`, text `"Write the test"`, indent `0` and lead `"- [x] 1.2 "`

#### Scenario: an indented task in progress {#gates/FR-079/S2}
- **GIVEN** the line `  - [~] Check the log`
- **WHEN** `Tasks.line/1` reads it
- **THEN** it returns box `:in_progress`, id `nil`, indent `2` and a lead that, followed by the text, is the line
