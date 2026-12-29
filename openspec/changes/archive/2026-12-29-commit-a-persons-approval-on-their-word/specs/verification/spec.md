## ADDED Requirements

### Requirement: `verification/FR-9128` - an approval commit opens its contract

The `readonly` step SHALL pass a change's `contract.yaml` when every
commit between the base's fork point and `HEAD` that changes it carries
`Approved-By: person` or `Approved-By: orchestrator`, a non-empty
`Approval-Rule:`, and a `Person:` whose email equals the commit's author
email and, when `persons:` is set, is listed there; when each such commit
changes only files under the changes root; and when the working tree
leaves the file as committed. Every other change to an approved change's
`contract.yaml` SHALL be judged as before. The step's refusal SHALL name
`mix gatehouse.openspec.approve CHANGE --commit` as the way an approved
contract changes.

#### Scenario: a person's approval commit passes {#verification/FR-9128/S1}
- **GIVEN** `readonly:` holding `openspec/changes/*/contract.yaml`, and a branch whose one commit approves the change `x` with `Approved-By: person`, `Approval-Rule: by-name` and the author as `Person:`
- **WHEN** the `readonly` step runs for an agent
- **THEN** it finds nothing for `openspec/changes/x/contract.yaml`

#### Scenario: a later edit of the approved contract {#verification/FR-9128/S2}
- **GIVEN** the branch of S1 and a later commit without the trailers that changes the same `contract.yaml`
- **WHEN** the `readonly` step runs for an agent
- **THEN** it blocks naming `openspec/changes/x/contract.yaml`

#### Scenario: a Person who is not the author {#verification/FR-9128/S3}
- **GIVEN** an approval commit whose `Person:` email differs from its author's
- **WHEN** the `readonly` step runs for an agent
- **THEN** it blocks naming `openspec/changes/x/contract.yaml`

#### Scenario: the refusal names the approve task {#verification/FR-9128/S4}
- **GIVEN** the `:readonly` step
- **WHEN** its fix line is read
- **THEN** it names `mix gatehouse.openspec.approve CHANGE --commit`
