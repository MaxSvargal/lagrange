## ADDED Requirements

### Requirement: `verification/FR-1188` - a change that modifies a guard needs a person

The guards SHALL be listed once, in `openspec/guards.txt`, one requirement
id per line: the verification requirements of the `:readonly`,
`test_integrity` and task-ledger steps (`verification/FR-1003`,
`verification/FR-1002`, `verification/FR-1004`), of the push guard
(`testing/FR-1112`) and of the hooks (`verification/FR-1050`,
`verification/FR-1052`). `mix gatehouse.openspec.approve` SHALL print, for
each change it reads, every requirement its spec delta modifies or removes
that the list holds, and SHALL record them in the change's `.openspec.yaml`
as `guards:`. It SHALL refuse such a change for the orchestrator actor
(`--by orchestrator`), naming the requirements and `--by person`, and
approve it for the person actor. A change whose delta only adds a
requirement or touches none in the list is approved as before.

#### Scenario: an orchestrator approval is refused {#verification/FR-1188/S1}
- **GIVEN** a valid draft whose delta modifies `verification/FR-1002`
- **WHEN** `mix gatehouse.openspec.approve --by orchestrator` runs on it
- **THEN** it prints `verification/FR-1002`, refuses the change naming `--by person`, and leaves it a draft

#### Scenario: a person approves and the change records the guard {#verification/FR-1188/S2}
- **GIVEN** the same draft, and one that removes `verification/FR-1003`
- **WHEN** a person approves both
- **THEN** both are approved, each printing its guards, and each `.openspec.yaml` holds `guards:` with those ids

#### Scenario: a change outside the list {#verification/FR-1188/S3}
- **GIVEN** a draft that modifies a requirement not in `openspec/guards.txt` and one that only adds a requirement
- **WHEN** the orchestrator approves both
- **THEN** both are approved and neither prints a guard
