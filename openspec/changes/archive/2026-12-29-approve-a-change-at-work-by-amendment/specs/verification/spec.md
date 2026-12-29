## ADDED Requirements

### Requirement: `verification/FR-1142` - a ticked task needs an approved contract

`mix openspec.check` SHALL fail for a change that is not
`skip_specs: true`, has a task ticked in its `tasks.md` and holds no
`contract.yaml`. Each finding SHALL name the change, the first ticked task
and its line, the count of ticked tasks and, when a proposed contract waits,
the approve task that moves it into place, with `--reapprove` when the
change is `in-progress`. A change that holds a `contract.yaml` SHALL pass
whatever its status, and so SHALL a change with no ticked task and a
change that sets `skip_specs: true`.

#### Scenario: ticked over a proposal {#verification/FR-1142/S1}
- **GIVEN** a change with two ticked tasks, a `proposed/contract.yaml` and no `contract.yaml`
- **WHEN** `mix openspec.check` runs
- **THEN** it fails naming the change, the first ticked task and its line, and the approve task that moves the proposed contract, with `--reapprove` for an `in-progress` change

#### Scenario: an approved contract {#verification/FR-1142/S2}
- **GIVEN** a change with ticked tasks and a `contract.yaml`, at any status
- **WHEN** the check runs
- **THEN** it reports nothing for that change

#### Scenario: nothing ticked, or no behavior {#verification/FR-1142/S3}
- **GIVEN** a change with no ticked task and no contract, and a `skip_specs: true` change with ticked tasks and no contract
- **WHEN** the check runs
- **THEN** it reports neither
