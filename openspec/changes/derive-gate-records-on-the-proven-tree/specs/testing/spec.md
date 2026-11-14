## ADDED Requirements

### Requirement: `testing/FR-1249` - a baseline step fails a lane only on findings the diff introduces

A gate step that reads a baseline or a ceiling SHALL compare its findings
on the tree with its findings at the base, and SHALL fail only on a finding
absent at the base. A finding that also holds at the base, a stale row of
`testing/FR-303` or a violation the base already had unlisted, SHALL be a
base note naming the row and the command that rewrites it, and SHALL NOT
fail the step. With no base to compare, every finding SHALL fail as before.

#### Scenario: a stale row from the base is a note {#testing/FR-1249/S1}
- **GIVEN** a base whose `surface.baseline` lists `Pkg.gone/0`, which no module defines, and a branch that does not touch that package
- **WHEN** `package_surface` runs on the branch
- **THEN** the step passes and prints a base note naming the row and the step's `--write`

#### Scenario: a row the diff makes stale fails {#testing/FR-1249/S2}
- **GIVEN** a base where `Pkg.used/0` is listed `unused` and holds, and a branch that adds a call to it from another package
- **WHEN** `package_surface` runs on the branch
- **THEN** the step fails naming the row and the calling module, as `testing/FR-303/S2` reads

#### Scenario: a violation the diff adds fails, one the base had is a note {#testing/FR-1249/S3}
- **GIVEN** a base with one unlisted unused export `Pkg.old/0`, and a branch that adds a second unlisted one `Pkg.new/0`
- **WHEN** `package_surface` runs on the branch
- **THEN** the step fails naming `Pkg.new/0` only, and prints a base note for `Pkg.old/0`
