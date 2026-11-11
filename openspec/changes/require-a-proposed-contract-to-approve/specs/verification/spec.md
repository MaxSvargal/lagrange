## ADDED Requirements

### Requirement: `verification/FR-1187` - an approval needs a contract to move

`mix gatehouse.openspec.approve CHANGE` SHALL refuse a change that has at
least one task in its `tasks.md` and holds neither `proposed/contract.yaml`
nor an approved `contract.yaml`, unless the change sets `skip_specs: true`.
The refusal SHALL name the change and the missing file, SHALL give the
fix (write `proposed/contract.yaml` with status `draft`, level, version,
`requires`, `resources` and a scenario list), SHALL leave the change a
draft and SHALL approve the other named changes. The `openspec-propose`
skill SHALL always write `proposed/contract.yaml` for a change that has
tasks.

#### Scenario: a change with tasks and no contract {#verification/FR-1187/S1}
- **GIVEN** a valid draft with tasks, no `proposed/contract.yaml` and no `contract.yaml`
- **WHEN** a person or the orchestrator runs `mix gatehouse.openspec.approve` on it
- **THEN** it refuses, names the missing `proposed/contract.yaml`, states how to write it and leaves the status a draft

#### Scenario: a contract waits or exists {#verification/FR-1187/S2}
- **GIVEN** one draft with a `proposed/contract.yaml` and one `skip_specs: true` draft with none
- **WHEN** both are approved
- **THEN** both are approved

#### Scenario: the propose skill writes the contract {#verification/FR-1187/S3}
- **GIVEN** the `openspec-propose` skill text shipped in the plugin
- **WHEN** a lint reads it
- **THEN** it tells the agent to write `proposed/contract.yaml` for every change with tasks
