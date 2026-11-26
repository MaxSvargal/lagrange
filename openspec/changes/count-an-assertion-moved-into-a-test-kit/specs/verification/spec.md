## ADDED Requirements

### Requirement: `verification/FR-1401` - an assertion moved into a test kit is moved

The `Gatehouse.SourceRules.TestIntegrity` rule SHALL read
`integrity: [kits: globs]`. An assertion line that a test file of the diff
loses and a file matching those globs adds, whitespace aside, SHALL count as
moved and on neither side. A file matching those globs SHALL NOT be judged
as a test file.

#### Scenario: a support file moved into a kit {#verification/FR-1401/S1}
- **GIVEN** a test support file with one assertion line, deleted, and a kit file matching `kits:` that adds the same line, with a `lib/` change in the diff
- **WHEN** an agent's diff is judged with `kits:` set, and again without it
- **THEN** the first finds nothing, and the second names the support file with one line removed and none added

#### Scenario: a kit that drops the assertion {#verification/FR-1401/S2}
- **GIVEN** the same deletion, and a kit file that does not hold the line
- **WHEN** the agent's diff is judged with `kits:` set
- **THEN** the step blocks naming the support file, and names no kit file
