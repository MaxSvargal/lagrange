## ADDED Requirements

### Requirement: `verification/FR-9147` - a contained SCR is accepted in one command

`mix gatehouse.openspec.scr.accept CHANGE --grant REF --reason TEXT`
SHALL, for each SCR of CHANGE whose status is not `accepted`, check that
its `Blast radius` is `contained`, set its status to `accepted`, and
write its `## Decision` with `By: person`, the date, `Grant: REF` and
the rationale TEXT. It SHALL add to CHANGE's `contract.yaml` a row for
each scenario of CHANGE's spec delta that the contract lacks, with the
test file whose `@tag scenario:` or `@tag subject:` names it and that
file's app. It SHALL make one commit of those files with `Approved-By:
person`, `Approval-Rule: grant`, `Person:` (git's `user.name
<user.email>`), `Grant: REF` and `Covers:` naming each written path.
`readonly` SHALL pass `contract.yaml` for that commit and no path its
`Covers:` does not name. It SHALL refuse, and write and commit nothing,
when an SCR is not `contained`, when a new scenario has no tagged test
or more than one, when the person is not in `persons:`, or when
`GATEHOUSE_ACTOR` is `agent` or `runner`.

#### Scenario: a contained SCR with a new scenario is accepted {#verification/FR-9147/S1}
- **GIVEN** a listed person, change `x` with a proposed SCR of blast radius `contained`, a spec delta adding `cap/FR-1/S3` that `contract.yaml` lacks, and a test file tagging `cap/FR-1/S3`
- **WHEN** they run `mix gatehouse.openspec.scr.accept x --grant "item 12" --reason "matches the recording"`
- **THEN** the SCR reads `Status: accepted` with `Grant: item 12`, `contract.yaml` has a row for `cap/FR-1/S3` with that test, and HEAD is one new commit carrying `Approval-Rule: grant` and `Grant: item 12`

#### Scenario: an SCR that is not contained is refused {#verification/FR-9147/S2}
- **GIVEN** change `x` with a proposed SCR of blast radius `cross-capability`
- **WHEN** a listed person runs the task
- **THEN** it exits non-zero naming the SCR and its blast radius, and HEAD and the files do not change

#### Scenario: an agent is refused {#verification/FR-9147/S3}
- **GIVEN** `GATEHOUSE_ACTOR=agent` and a contained SCR
- **WHEN** the task runs
- **THEN** it exits non-zero and HEAD does not move

#### Scenario: a grant commit opens only the contract it covers {#verification/FR-9147/S4}
- **GIVEN** a listed person's commit with `Approved-By: person`, `Approval-Rule: grant`, `Grant: item 12` and `Covers: openspec/changes/x/contract.yaml`, changing `openspec/changes/x/contract.yaml` and `openspec/changes/y/contract.yaml`
- **WHEN** `readonly` runs for the agent
- **THEN** `openspec/changes/x/contract.yaml` passes and `openspec/changes/y/contract.yaml` is refused
