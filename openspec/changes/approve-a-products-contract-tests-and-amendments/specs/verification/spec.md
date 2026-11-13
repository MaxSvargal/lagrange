## ADDED Requirements

### Requirement: `verification/FR-1210` - an approval refuses a proposed file it would not move

`mix gatehouse.openspec.approve` SHALL refuse, with the `Gatehouse.Refusal`
key `approve.proposed_unmoved`, a change whose folder holds a file the
approval would not move: any file under `proposed/` when
`openspec: [proposed_contract:]` is unset, and, when it is set, any file
in the proposed contract's directory other than the proposed contract and
the files under `proposed_contract_dir:` (`verification/FR-1211`). The
refusal SHALL name the change, the first such file and the setting that
would move it, and nothing SHALL be written; `--check` SHALL report the
same refusal. A change with no such file SHALL be approved as before.

#### Scenario: no setting, a proposed contract {#verification/FR-1210/S1}
- **GIVEN** a product tree whose `.gatehouse.exs` has no `openspec: [proposed_contract:]`, and a valid draft holding `proposed/contract.yaml`
- **WHEN** a person runs `mix gatehouse.openspec.approve` on it
- **THEN** it exits non-zero naming the change, `proposed/contract.yaml` and `proposed_contract:`, prints no "approved" line, and the draft's status and files are unchanged

#### Scenario: a test directory with no setting for it {#verification/FR-1210/S2}
- **GIVEN** `proposed_contract: "proposed/contract.yaml"`, no `proposed_contract_dir:`, and a draft holding `proposed/contract.yaml` and `proposed/contract/order_test.exs`
- **WHEN** a person approves it
- **THEN** it is refused naming `proposed/contract/order_test.exs` and `proposed_contract_dir:`, and nothing is written

#### Scenario: nothing proposed {#verification/FR-1210/S3}
- **GIVEN** a tree with no `proposed_contract:` setting and a valid draft with no `proposed/` folder
- **WHEN** a person approves it
- **THEN** its status is set to approved as before

### Requirement: `verification/FR-1211` - a proposed contract's test directory moves with it

When `openspec: [proposed_contract_dir:]` names a directory relative to a
change folder, the approval SHALL move every file under it, keeping its
relative path, to the same path less the proposed contract's directory
(`proposed/contract/` becomes `contract/`), in the same write and commit
that moves the proposed contract, and SHALL remove the emptied proposed
directories. When the change holds no `contract.yaml` and the target
directory exists, the approval SHALL refuse with
`approve.contract_dir_exists`, naming it, and write nothing. When the
change holds a `contract.yaml`, a target file the proposed directory
replaces SHALL pass `verification/FR-1212`, and a target file it lacks SHALL
stay. Every refusal SHALL be decided before the first file moves.

#### Scenario: the yaml and its tests in one commit {#verification/FR-1211/S1}
- **GIVEN** `proposed_contract: "proposed/contract.yaml"`, `proposed_contract_dir: "proposed/contract"`, and a valid draft holding both, with two test files
- **WHEN** a person runs `mix gatehouse.openspec.approve CHANGE --commit`
- **THEN** one commit holds `contract.yaml`, `contract/` with both files and the status, and the change has no `proposed/` folder

#### Scenario: the target exists {#verification/FR-1211/S2}
- **GIVEN** the settings of S1, and a draft holding no `contract.yaml`, a `proposed/contract/` and a `contract/` folder
- **WHEN** a person approves it
- **THEN** it is refused with `approve.contract_dir_exists` naming `contract/`, and every file is where it was

### Requirement: `verification/FR-1212` - an amendment only widens an approved contract

When a change already holds a `contract.yaml`, the approval of its
proposed contract SHALL refuse with `approve.narrows`, writing nothing,
unless the proposed contract widens the approved one: every approved
`scenarios:` entry SHALL be present with the same `id`, `test` and `app`;
every other approved top-level key SHALL be present and judged additive by
the comparator; and every approved file under `contract/` the proposed
directory replaces SHALL be judged additive by the comparator. The
comparator SHALL be the module `openspec: [contract_comparator:]` names,
implementing `Gatehouse.OpenSpec.ContractComparator`, whose callbacks
judge a top-level key's two values and a test file's two texts as
`:additive` or `{:narrower, reason}`. The default,
`Gatehouse.OpenSpec.ContractComparator.Lines`, SHALL judge equal values
additive, a list additive when it holds each approved element, a mapping
additive when it holds each approved key with an additive value,
`version:` additive when it is not smaller, and a file additive when the
approved file's lines occur in it in order. The refusal SHALL name each
dropped or changed scenario, key and file with the comparator's reason,
and its `fix:` line SHALL name `--narrow` and an SCR. `--reapprove`
SHALL accept the statuses `openspec: [reapprove_statuses:]` lists,
default `["in-progress"]`, and keep the status. The approval commit SHALL
carry `Approval-Kind: amendment` and one `Amends: <change>` trailer for
each approved change that held a `contract.yaml`.

#### Scenario: a widening amendment {#verification/FR-1212/S1}
- **GIVEN** an in-progress change whose approved contract lists one scenario and one test file, and whose proposed contract adds a scenario and appends a test to that file
- **WHEN** a person runs `mix gatehouse.openspec.approve CHANGE --reapprove --commit`
- **THEN** `contract.yaml` and `contract/` are the proposed ones, the status stays `in-progress`, and the commit carries `Approval-Kind: amendment` and `Amends: CHANGE`

#### Scenario: an approved scenario changes its test {#verification/FR-1212/S2}
- **GIVEN** the approved contract of S1, and a proposed contract that lists its scenario with another `test:` and drops nothing else
- **WHEN** a person re-approves the change
- **THEN** it is refused with `approve.narrows` naming the scenario id and both tests, and `contract.yaml` is unchanged

#### Scenario: a rewritten section or test file {#verification/FR-1212/S3}
- **GIVEN** an approved contract with `non_goals: [a, b]` and a test file, and a proposed contract with `non_goals: [a]` whose test file has lost a line
- **WHEN** a person re-approves the change
- **THEN** it is refused naming `non_goals` and the test file, and nothing is written

#### Scenario: a product's comparator {#verification/FR-1212/S4}
- **GIVEN** the change of S3 with only its test file reformatted, and `contract_comparator:` naming a test module that judges that file additive
- **WHEN** a person re-approves the change
- **THEN** it is approved, and with the default comparator the same tree is refused

#### Scenario: amending an implemented change {#verification/FR-1212/S5}
- **GIVEN** `reapprove_statuses: ["in-progress", "implemented"]` and an `implemented` change with a widening proposed contract
- **WHEN** a person re-approves it
- **THEN** it is approved and its status stays `implemented`, and without that setting it is refused with `approve.not_draft`

### Requirement: `verification/FR-1213` - a person narrows an approved contract by an accepted SCR

`mix gatehouse.openspec.approve CHANGE --narrow` SHALL approve a proposed
contract that `verification/FR-1212` finds narrower only when the run is a
person's (`--by person`, `GATEHOUSE_ACTOR` unset), names exactly one
change, and the change's `scr/` holds an accepted SCR
(`Gatehouse.OpenSpec.Scr.accepted?/1`) whose `Covers:` lines name every
narrowed element: `contract.yaml#<scenario id>`, `contract.yaml#<key>` or
`contract/<path>`. A `contract/` file such an SCR covers and the proposed
directory lacks SHALL be removed in the same commit. It SHALL refuse
`--narrow` with `--by orchestrator`, for an `agent` or `runner` actor, or
with more than one change, with `approve.narrow_actor`, and a narrowing
an accepted SCR does not cover with `approve.narrow_scr`, naming each
uncovered element. Every other rule of the approval SHALL hold. The
commit SHALL carry `Approval-Kind: narrowing` and `Amends: <change>`.

#### Scenario: a covered narrowing {#verification/FR-1213/S1}
- **GIVEN** an in-progress change whose approved contract lists two scenarios with a test file each, a proposed contract that drops one scenario and its file, and an SCR with `Decision: accepted` covering both
- **WHEN** a person runs `mix gatehouse.openspec.approve CHANGE --narrow --reapprove --commit`
- **THEN** `contract.yaml` lacks the scenario, the test file is gone, and the commit carries `Approval-Kind: narrowing` and `Amends: CHANGE`

#### Scenario: not a person {#verification/FR-1213/S2}
- **GIVEN** the tree of S1
- **WHEN** the command runs with `--by orchestrator`, or with `GATEHOUSE_ACTOR=agent`
- **THEN** it is refused with `approve.narrow_actor` and nothing is written

#### Scenario: an uncovered narrowing {#verification/FR-1213/S3}
- **GIVEN** the tree of S1 with the SCR's `Decision:` line removed, and again with its `Covers:` naming only the scenario
- **WHEN** a person runs the command of S1
- **THEN** each is refused with `approve.narrow_scr`, the second naming only the test file, and nothing is written
