## ADDED Requirements

### Requirement: `verification/FR-1008` — a person approves changes in one command

`mix gatehouse.openspec.approve CHANGE...` SHALL set the status of each
named change to approved, through the product's dialect, after
`openspec validate --strict` and the status check pass for it;
`--ready` SHALL name every draft that holds its design, tasks and
contract and carries no `plan: ready`. A change
that fails SHALL be named with its reason and left a draft, and the rest
SHALL be approved. `--commit` SHALL make one commit for the run, naming
the person. When the dialect names a proposed contract path, the command
SHALL move the change's proposed contract to the contract's path in the
same commit. The command SHALL refuse to run when `GATEHOUSE_ACTOR` is
`agent`.

#### Scenario: a wave at once {#verification/FR-1008/S1}
- **GIVEN** three valid drafts
- **WHEN** a person runs `mix gatehouse.openspec.approve` naming them with `--commit`
- **THEN** all three are approved in one commit naming the person

#### Scenario: one bad draft {#verification/FR-1008/S2}
- **GIVEN** two valid drafts and one that `openspec validate --strict` refuses
- **WHEN** a person approves all three
- **THEN** the two are approved, and the third is named with the validator's reason and stays a draft

#### Scenario: a proposed contract {#verification/FR-1008/S4}
- **GIVEN** a product whose dialect names `proposed/contract.yaml` and a draft holding one
- **WHEN** a person approves the draft with `--commit`
- **THEN** the approval commit moves it to the change's `contract.yaml` and sets the status

#### Scenario: an agent {#verification/FR-1008/S3}
- **WHEN** the command runs with `GATEHOUSE_ACTOR=agent`
- **THEN** it refuses and no metadata changes

### Requirement: `verification/FR-1009` — an agent's diff cannot approve a change

The status check SHALL refuse, for an agent actor, a diff against the
base that moves a change's status to approved, naming the change.

#### Scenario: a coder approves its own change {#verification/FR-1009/S1}
- **WHEN** an agent's diff sets `status: approved` in a change's metadata
- **THEN** the check fails naming that change, and the same diff passes with `GATEHOUSE_ACTOR` unset

### Requirement: `verification/FR-1010` — blast radius is the only stored autonomy fact

The status check SHALL report a change whose metadata holds `autonomy:`,
or the dialect's name for it, and `mix gatehouse.openspec.status --fix`
SHALL remove the key and change nothing else in the file.

#### Scenario: the key removed {#verification/FR-1010/S1}
- **GIVEN** a change with `blast_radius: critical` and `autonomy: human-authored`
- **WHEN** `mix gatehouse.openspec.status --fix` runs
- **THEN** the file holds `blast_radius: critical` and no `autonomy:`, and its other lines are unchanged
