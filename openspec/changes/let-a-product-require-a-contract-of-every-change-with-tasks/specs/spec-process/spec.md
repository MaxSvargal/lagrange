## ADDED Requirements

### Requirement: `verification/FR-1396` - a product chooses which changes need a contract, and a change can decline one

With `openspec: [contract_required: :tasks]` in `.gatehouse.exs`,
`mix gatehouse.openspec.approve CHANGE` SHALL refuse a change that has at
least one task in its `tasks.md` and holds neither an approved
`contract.yaml` nor the proposed contract, whether or not it sets
`skip_specs: true`, unless its `.openspec.yaml` sets `contract: none`. The
refusal SHALL name the missing file and the `contract: none` declaration as
the two fixes. With the default `contract_required: :unless_skip_specs`, the
rule SHALL stay as `verification/FR-1187` states it. A change that sets
`contract: none` SHALL be approved without a contract, with the note
`contract: none` in the output, and SHALL be refused, under either value,
when it also holds `contract.yaml` or the proposed contract.

#### Scenario: a skip_specs change with tasks needs a contract when the product says so {#verification/FR-1396/S1}
- **GIVEN** `.gatehouse.exs` with `openspec: [proposed_contract: "proposed/contract.yaml", contract_required: :tasks]` and a valid draft with `skip_specs: true`, one task and no contract
- **WHEN** `mix gatehouse.openspec.approve` runs on it
- **THEN** it refuses with `approve.no_contract`, names `proposed/contract.yaml` and `contract: none`, and the status stays draft

#### Scenario: a declared none is approved with a note {#verification/FR-1396/S2}
- **GIVEN** the settings of S1 and a draft with tasks, no contract and `contract: none`
- **WHEN** it is approved
- **THEN** it is approved and the output carries `contract: none`

#### Scenario: none beside a contract is refused {#verification/FR-1396/S3}
- **GIVEN** default settings and a draft with `contract: none` and a `proposed/contract.yaml`
- **WHEN** it is approved
- **THEN** it refuses with `approve.contract_none_with_contract` and the status stays draft

#### Scenario: the default keeps the skip_specs exemption {#verification/FR-1396/S4}
- **GIVEN** settings without `contract_required:` and a `skip_specs: true` draft with tasks and no contract
- **WHEN** it is approved
- **THEN** it is approved
