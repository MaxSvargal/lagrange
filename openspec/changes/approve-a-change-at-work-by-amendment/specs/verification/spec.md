## ADDED Requirements

### Requirement: `verification/FR-1108` - a change at work is approved by its proposed contract

`mix gatehouse.openspec.approve CHANGE...` SHALL approve an `in-progress`
change that holds a proposed contract (`openspec: [proposed_contract:]`).
The command SHALL move the proposed file to `contract.yaml`, replacing the
one the change has, and SHALL leave the change's status as it is. When the
change has a `contract.yaml` the approval is an amendment; when it has
none and at least one task is ticked the approval is retroactive. With
`--commit` the commit SHALL carry an `Approval-Kind:` trailer naming
`amendment` or `retroactive`, and a draft's commit SHALL carry none. The
command SHALL apply every other check and refusal of
`verification/FR-1008` as it does to a draft: the status check,
`openspec validate --strict`, the proposed-contract findings, the
orchestrator's refusals and the actor rules. An `in-progress` change with
no proposed contract, and a `verified` change, SHALL be refused as
before. `--check` SHALL name the kind it would approve and write nothing.

#### Scenario: an amendment {#verification/FR-1108/S1}
- **GIVEN** an `in-progress` change with a `contract.yaml` and a different `proposed/contract.yaml`
- **WHEN** a person runs the approve task on it with `--commit`
- **THEN** `contract.yaml` holds the proposed file, `proposed/` is gone, the status still reads `in-progress`, and the commit carries `Approval-Kind: amendment`

#### Scenario: after the fact {#verification/FR-1108/S2}
- **GIVEN** an `in-progress` change with a ticked task, no `contract.yaml` and a `proposed/contract.yaml`
- **WHEN** the orchestrator runs the approve task on it with `--by orchestrator --commit`
- **THEN** `contract.yaml` holds the proposed file, the status still reads `in-progress`, and the commit carries `Approved-By: orchestrator` and `Approval-Kind: retroactive`

#### Scenario: every other check applies {#verification/FR-1108/S3}
- **GIVEN** an `in-progress` change whose proposed contract lists a scenario its specs do not hold, one that `openspec validate --strict` refuses, and one marked `critical`
- **WHEN** the approve task runs on each, the last with `--by orchestrator`, and an agent runs it on a fourth
- **THEN** each of the first three is named with its reason and keeps its `contract.yaml`, and the agent is refused

#### Scenario: nothing to approve {#verification/FR-1108/S4}
- **GIVEN** an `in-progress` change with no proposed contract, and a `verified` change with one
- **WHEN** the approve task runs on both
- **THEN** each is named as refused, and no file changes

#### Scenario: the dry run {#verification/FR-1108/S5}
- **GIVEN** an `in-progress` change with a proposed contract
- **WHEN** the approve task runs with `--check`
- **THEN** it names the change and its kind as it would approve it, and writes and commits nothing

### Requirement: `verification/FR-1109` - a ticked task needs an approved contract

`mix gatehouse.openspec.check` SHALL fail for a change that is not
`skip_specs: true`, has a task ticked in its `tasks.md` and holds no
`contract.yaml`. Each finding SHALL name the change, the first ticked task
and its line, the count of ticked tasks and, when a proposed contract waits,
the approve task that moves it into place. A change that holds a
`contract.yaml` SHALL pass whatever its status, and so SHALL a change with
no ticked task and a change that sets `skip_specs: true`.

#### Scenario: ticked over a proposal {#verification/FR-1109/S1}
- **GIVEN** a change with two ticked tasks, a `proposed/contract.yaml` and no `contract.yaml`
- **WHEN** `mix gatehouse.openspec.check` runs
- **THEN** it fails naming the change, the first ticked task and its line, and the approve task that moves the proposed contract

#### Scenario: an approved contract {#verification/FR-1109/S2}
- **GIVEN** a change with ticked tasks and a `contract.yaml`, at any status
- **WHEN** the check runs
- **THEN** it reports nothing for that change

#### Scenario: nothing ticked, or no behavior {#verification/FR-1109/S3}
- **GIVEN** a change with no ticked task and no contract, and a `skip_specs: true` change with ticked tasks and no contract
- **WHEN** the check runs
- **THEN** it reports neither
