## ADDED Requirements

### Requirement: `verification/FR-1114` - approval moves the proposed contract's tests with it

When the `openspec: [proposed_contract:]` setting names a file, the
approval task SHALL treat the folder beside it with the file's name
less its extension (`proposed/contract/` for `proposed/contract.yaml`)
as the proposed contract's tests, and SHALL move that folder to the
change's `contract/` in the same write that moves the proposed contract
to `contract.yaml`. It SHALL refuse the change, writing nothing for it,
when the folder is empty, when a test the proposed contract names under
`contract/` is missing from the folder, or when `contract.yaml` or
`contract/` already exists while its source waits. It SHALL name each
other entry of the proposed folder and leave it in place.

#### Scenario: the tests move with the contract {#verification/FR-1114/S1}
- **GIVEN** `proposed_contract: "proposed/contract.yaml"` and a draft whose `proposed/contract.yaml` names `contract/a_test.exs`, held in `proposed/contract/a_test.exs`
- **WHEN** a person approves the draft with `--commit`
- **THEN** the approval commit holds `contract.yaml` and `contract/a_test.exs`, the change has no `proposed/` folder, and the status is `approved`

#### Scenario: a named test is missing {#verification/FR-1114/S2}
- **GIVEN** the draft of S1 without `proposed/contract/a_test.exs`, and a second valid draft
- **WHEN** a person approves both
- **THEN** the first is refused with a reason naming `contract/a_test.exs`, its files and status are unchanged, and the second is approved

#### Scenario: a target is taken {#verification/FR-1114/S3}
- **GIVEN** the draft of S1 that also holds a `contract/` folder
- **WHEN** a person approves it
- **THEN** it is refused with a reason naming `contract/`, and nothing in the change is moved or written

#### Scenario: other entries stay {#verification/FR-1114/S4}
- **GIVEN** the draft of S1 that also holds `proposed/notes.md`
- **WHEN** a person approves it
- **THEN** the contract and its tests move, `proposed/notes.md` stays, and the output names it

### Requirement: `verification/FR-1115` - a person's autonomy is the person's to approve

`--by orchestrator` SHALL refuse, naming the reason, a change whose
`autonomy:` is `human-authored` or `human`, as it refuses a `critical`
change. A person approving by name SHALL NOT be refused for it.

#### Scenario: the orchestrator leaves it {#verification/FR-1115/S1}
- **GIVEN** a `contained` draft with `autonomy: human-authored` and a `contained` draft with `autonomy: attended`
- **WHEN** the approval task runs with both and `--by orchestrator --commit`
- **THEN** the attended draft is approved, and the other is named as the person's to decide, citing `autonomy`, and stays a draft

#### Scenario: the person approves it {#verification/FR-1115/S2}
- **GIVEN** the `autonomy: human-authored` draft of S1
- **WHEN** a person approves it by name
- **THEN** it is approved

### Requirement: `verification/FR-1116` - approving what is already approved is a refusal

The approval task SHALL approve without a flag only a change whose
status is `draft`. A change whose status is `approved` SHALL be refused
as one whose status is `in-progress` is under `verification/FR-1103`:
with a reason naming its status and a `fix:` line naming `--reapprove`
when something waits in its proposed folder, and naming that nothing
waits otherwise. A run in which any named change is refused SHALL exit
non-zero, after approving the rest.

#### Scenario: a second run {#verification/FR-1116/S1}
- **GIVEN** an approved change with no proposed folder
- **WHEN** a person runs the approval task naming it, with `--commit`
- **THEN** the task exits non-zero naming the change as already approved with nothing waiting, makes no commit, and writes no file

#### Scenario: mixed with a draft {#verification/FR-1116/S2}
- **GIVEN** the approved change of S1 and a valid draft
- **WHEN** a person approves both with `--commit`
- **THEN** the draft is approved in one commit, the approved change is named, and the task exits non-zero

### Requirement: `verification/FR-1117` - a contract test written after approval reaches the contract

After a change is approved, an agent SHALL write a new contract test to
the proposed tests folder of `verification/FR-1114`, never to
`contract/`. `--reapprove` on a change whose status is `approved` or
`in-progress` SHALL move each file of that folder into `contract/` when
the change's contract (or its proposed contract, when one also waits)
names it under `contract/`, SHALL keep the status, and SHALL make the
same checks and actor rules as `verification/FR-1103`. It SHALL refuse
the change, moving nothing, when a file is not named by the contract or
when its target already exists. The lane protocol skill SHALL state
where the agent writes the test and the command the person or the
orchestrator runs.

#### Scenario: a late test moves {#verification/FR-1117/S1}
- **GIVEN** an approved change whose `contract.yaml` names `contract/b_test.exs`, with no `contract/b_test.exs` and with `proposed/contract/b_test.exs`
- **WHEN** a person runs the approval task naming it with `--reapprove --commit`
- **THEN** the commit moves the file to `contract/b_test.exs`, `contract.yaml` is unchanged, and the status stays `approved`

#### Scenario: an unnamed or overwriting test {#verification/FR-1117/S2}
- **GIVEN** the change of S1 whose proposed tests folder also holds `c_test.exs`, which no contract names, or whose `contract/b_test.exs` already exists
- **WHEN** a person runs the approval task naming it with `--reapprove`
- **THEN** it is refused naming the file, and nothing moves

#### Scenario: an agent {#verification/FR-1117/S3}
- **GIVEN** the change of S1 and `GATEHOUSE_ACTOR=agent`
- **WHEN** the approval task runs naming it with `--reapprove`
- **THEN** it is refused and nothing moves
