## MODIFIED Requirements

### Requirement: `verification/FR-1031` - a draft's colliding ids are renumbered at the trial merge

When a lane's draft change holds a requirement id that the merged base
also holds for different text, the trial merge SHALL move the lane's id
to the next free id of its namespace in every file of that change and in
the lane's tests and contract draft, in one commit. An id of an
archived change SHALL NOT be renumbered; the trial merge SHALL fail
naming it. A contested id of an approved or in-progress change SHALL be
renumbered by `verification/FR-1111`: `contract.yaml` stays unchanged and
one ids-only approve item is queued, instead of failing.

#### Scenario: a draft id taken on the base {#verification/FR-1031/S1}
- **GIVEN** a lane whose draft change adds `platform/FR-200` while the base has since added `platform/FR-200` in another change, and the next free id is `platform/FR-201`
- **WHEN** the trial merge runs
- **THEN** the lane's change, its tests and its contract draft name `platform/FR-201`, one commit holds the move, and `mix gatehouse.openspec.ids` reports 0 collisions

#### Scenario: an approved id taken {#verification/FR-1031/S2}
- **GIVEN** the collision of S1 where the lane's change has `status: approved`
- **WHEN** the trial merge runs
- **THEN** it renumbers by `verification/FR-1111`: the change, its tests and `proposed/contract.yaml` name the next free id, `contract.yaml` is unchanged, and the person queue holds one ids-only approve item

## ADDED Requirements

### Requirement: `verification/FR-1111` - renumbering approved work goes through a proposed contract

When the trial merge renumbers an id of a change whose status is
`approved` or `in-progress`, it SHALL rename the id in the change's
specs, tasks and design and in the lane's tests, SHALL write the renamed
contract to the change's `proposed/contract.yaml`, and SHALL leave
`contract.yaml` unchanged. It SHALL queue one approve item naming the
change and the id map. An archived change or an id a spec holds SHALL
NOT be renumbered.

#### Scenario: an approved id taken {#verification/FR-1111/S1}
- **GIVEN** a fixture base where a lane's approved change adds `platform/FR-200` and the base has since added `platform/FR-200` in an earlier-created change, and the next free id is `platform/FR-201`
- **WHEN** the trial merge runs
- **THEN** the lane's change and tests name `platform/FR-201`, `proposed/contract.yaml` names `platform/FR-201/S1`, `contract.yaml` still names `platform/FR-200/S1` byte for byte, and the person queue holds one approve item naming `platform/FR-200 -> platform/FR-201`

#### Scenario: a proposed contract already present {#verification/FR-1111/S2}
- **GIVEN** the fixture of S1 where the change already has a `proposed/contract.yaml` that adds a scenario
- **WHEN** the trial merge runs
- **THEN** the rename applies to the existing proposed contract, which keeps the added scenario

### Requirement: `verification/FR-1112` - an id map is approved on its own

The approval task with `--ids-only` SHALL approve a
`proposed/contract.yaml` that equals `contract.yaml` rewritten through
the id map of the change's renamed requirement headings, with the actor
rules of approval, letting the orchestrator approve, and SHALL leave the
change's status as it was. A proposed contract with any other difference
SHALL be refused, naming the first differing line and the full approval
to run instead.

#### Scenario: ids only, approved by the orchestrator {#verification/FR-1112/S1}
- **GIVEN** the fixture after `verification/FR-1111/S1`, with the change `in-progress`
- **WHEN** the orchestrator runs the approval task on the change with `--ids-only`
- **THEN** `contract.yaml` names `platform/FR-201/S1`, `proposed/contract.yaml` is gone, and the status is `in-progress`

#### Scenario: more than ids {#verification/FR-1112/S2}
- **GIVEN** the fixture of S1 where `proposed/contract.yaml` also changes a scenario's `test:` path
- **WHEN** the orchestrator runs the approval task on the change with `--ids-only`
- **THEN** it exits non-zero naming the `test:` line and a `fix:` line naming `--reapprove`, and `contract.yaml` is unchanged

#### Scenario: an agent cannot approve ids {#verification/FR-1112/S3}
- **GIVEN** the fixture of S1
- **WHEN** an agent actor runs the approval task on the change with `--ids-only`
- **THEN** it is refused as any agent approval is, and `contract.yaml` is unchanged
