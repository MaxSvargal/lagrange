## ADDED Requirements

### Requirement: `verification/FR-1008` — a person approves changes in one command

`mix gatehouse.openspec.approve CHANGE...` SHALL set the status of each
named change to approved, written through the product's dialect
(`verification/FR-1024`), after `openspec validate --strict` and the
status check pass for it. A change that fails SHALL be named with its
reason and left a draft, and the rest SHALL be approved. `--commit` SHALL
make one commit for the run, whose trailers name who approved
(`Approved-By: person` or `orchestrator`) and the rule
(`Approval-Rule:`), and the person. When the
`openspec: [proposed_contract:]` setting names a path, the command SHALL
move the change's proposed contract to `contract.yaml` in the same
commit; this move is the only way a contract reaches `contract.yaml`,
and the plan landing of `coding-loop/FR-027` runs the same step as the
runner, naming the person whose approval it carries and the rule
`loop.plan_approval=auto`.
`--by orchestrator` SHALL mark an approval the orchestrator makes without
asking the person, and SHALL refuse, naming the reason, a change that
edits the principles or the `openspec:` settings, a `critical` change,
and a change whose proposed contract names a resource or scenario app
its proposal does not; those are the person's. The command SHALL refuse
to run when `GATEHOUSE_ACTOR` is `agent` or `runner`.

#### Scenario: several at once {#verification/FR-1008/S1}
- **GIVEN** three valid drafts
- **WHEN** a person runs `mix gatehouse.openspec.approve` naming them with `--commit`
- **THEN** all three are approved in one commit naming the person

#### Scenario: one bad draft {#verification/FR-1008/S2}
- **GIVEN** two valid drafts and one that `openspec validate --strict` refuses
- **WHEN** a person approves all three
- **THEN** the two are approved, and the third is named with the validator's reason and stays a draft

#### Scenario: an agent {#verification/FR-1008/S3}
- **WHEN** the command runs with `GATEHOUSE_ACTOR=agent`, or with `GATEHOUSE_ACTOR=runner`
- **THEN** it refuses and no metadata changes

#### Scenario: a proposed contract {#verification/FR-1008/S4}
- **GIVEN** `proposed_contract: "proposed/contract.yaml"` and a draft holding one
- **WHEN** a person approves the draft with `--commit`
- **THEN** the approval commit moves it to the change's `contract.yaml` and sets the status

#### Scenario: the orchestrator approves {#verification/FR-1008/S6}
- **GIVEN** a `contained` draft whose proposed contract names only resources its proposal names, and a `critical` draft
- **WHEN** the command runs with both and `--by orchestrator --commit`
- **THEN** the contained draft is approved in a commit whose trailers read `Approved-By: orchestrator` and its rule, and the critical draft is named as the person's to decide and stays a draft

### Requirement: `verification/FR-1009` — an agent's diff cannot approve a change

`GATEHOUSE_ACTOR` names the actor as `verification/FR-1003` defines it:
`agent`, `runner`, or unset for a person. The status check SHALL refuse, for `agent`, a diff against the base that
moves a change's status to approved, naming the change.

#### Scenario: a coder approves its own change {#verification/FR-1009/S1}
- **WHEN** an agent's diff sets `status: approved` in a change's metadata
- **THEN** the check fails naming that change, and the same diff passes with `GATEHOUSE_ACTOR` unset or `runner`

### Requirement: `verification/FR-1033` - a proposed contract is checked against its change

When `openspec: [proposed_contract:]` names a path, `mix
gatehouse.openspec.check` SHALL check each open change's file at that
path: it SHALL parse with the reader `contract.yaml` is read with, every
scenario id it lists SHALL be a scenario of the change's spec deltas,
and every full scenario id (`capability/FR-N/Sn`) the change's
`tasks.md` names from those deltas SHALL be listed in it. Each finding
SHALL name the change, the file and the id or key. An agent MAY write
the proposed contract (`verification/FR-1009` governs only the status).
Lagrange's own `.gatehouse.exs` SHALL set `proposed_contract:
"proposed/contract.yaml"`.

#### Scenario: an unknown scenario id {#verification/FR-1033/S1}
- **GIVEN** `proposed_contract: "proposed/contract.yaml"`, and a draft whose proposed contract lists `coding-loop/FR-099/S1`, which its specs do not hold
- **WHEN** `mix gatehouse.openspec.check` runs
- **THEN** it fails naming the change, `proposed/contract.yaml` and `coding-loop/FR-099/S1`

#### Scenario: a task's scenario missing from the contract {#verification/FR-1033/S2}
- **GIVEN** a draft whose `tasks.md` verifies `coding-loop/FR-042/S2` from its specs, and whose proposed contract does not list it
- **WHEN** the check runs
- **THEN** it fails naming `coding-loop/FR-042/S2`

#### Scenario: a contract that does not parse {#verification/FR-1033/S3}
- **WHEN** a draft's proposed contract holds a `scenarios:` entry with no `test:` key
- **THEN** the check fails naming the change and the entry, and a draft without a proposed contract passes

### Requirement: `verification/FR-1010` — blast radius is the only stored autonomy fact

The status check SHALL report a change whose metadata holds `autonomy:`,
or the dialect's name for it, and `mix gatehouse.openspec.status --fix`
SHALL remove the key and change nothing else in the file.

#### Scenario: the key removed {#verification/FR-1010/S1}
- **GIVEN** a change with `blast_radius: critical` and `autonomy: human-authored`
- **WHEN** `mix gatehouse.openspec.status --fix` runs
- **THEN** the file holds `blast_radius: critical` and no `autonomy:`, and its other lines are unchanged
