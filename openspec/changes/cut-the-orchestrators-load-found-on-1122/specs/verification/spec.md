## ADDED Requirements

### Requirement: `verification/FR-1394` - an approval labels a line `error:` only when it refused

`mix gatehouse.openspec.approve` SHALL print `error:` only on a line whose
cause refused the approval, and SHALL then exit non-zero and commit nothing.
A line that does not refuse, such as the `ready:` lines of
`verification/FR-1178` for an open dependency or the `unbacked:` lines of
`verification/FR-1294`, SHALL be labelled `note:`. With `--commit`, the last
line SHALL name the commit made or say that none was made.

#### Scenario: open dependencies do not read as errors {#verification/FR-1394/S1}
- **GIVEN** a draft change with three `depends_on` entries that have not landed and nothing else wrong
- **WHEN** `mix gatehouse.openspec.approve CHANGE --commit` runs
- **THEN** it prints three `note:` lines and no `error:` line, commits, exits 0, and the last line names the commit

#### Scenario: an error means no commit {#verification/FR-1394/S2}
- **GIVEN** a change the approval refuses
- **WHEN** the same command runs
- **THEN** an `error:` line names the cause, no commit is made, the command exits non-zero, and the last line says no commit was made
