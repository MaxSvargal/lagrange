## ADDED Requirements

### Requirement: `verification/FR-12282` - every kind of status finding ends with a fix line

`mix gatehouse.openspec.status`, with and without `--list`, SHALL end with the fix line of each kind of finding it
printed. A finding in a change's metadata SHALL have a line of its own, and a kind the table has no line for SHALL get
the default line, never an error of the task.

#### Scenario: a finding in the metadata {#verification/FR-12282/S1}
- **GIVEN** a change whose task carries `{hold: }` with no reason
- **WHEN** `mix gatehouse.openspec.status --list` runs
- **THEN** it prints the finding and is refused with the fix line for change metadata

#### Scenario: every kind the check knows {#verification/FR-12282/S2}
- **WHEN** each kind the status check gives, and one it does not know, is asked for its fix line
- **THEN** each has one, and the unknown kind has the default
