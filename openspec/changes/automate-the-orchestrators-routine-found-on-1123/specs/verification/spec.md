## ADDED Requirements

### Requirement: `verification/FR-1395` - pre-push refuses a draft branch that edits an approved change

When a branch named `draft/*` is pushed, the pre-push hook's `mix openspec.check` SHALL compare the pushed head with the merge base of the remote's `main`, and SHALL refuse the push when the diff adds, changes or deletes a `proposal.md`, a `design.md` or a file under `specs/` of a change whose `.openspec.yaml` on the remote's `main` reads any status other than `draft`. The refusal SHALL name each such change, its status and the paths, and SHALL say to propose the edit as a new draft change. It SHALL hold for every actor, a person's push included. A change the branch adds, or one whose status on the remote's `main` is `draft`, SHALL pass. The change's `tasks.md`, its `person/` files and an archived change SHALL be outside this rule.

#### Scenario: a draft branch edits an approved proposal {#verification/FR-1395/S1}
- **GIVEN** a remote whose `main` holds change `a` with `status: approved`, and a branch `draft/x` that changes `openspec/changes/a/proposal.md` and adds a new draft change `b`
- **WHEN** the branch is pushed with the shipped pre-push hook and `GATEHOUSE_ACTOR` unset
- **THEN** the push is refused, and the message names `a`, `approved` and `openspec/changes/a/proposal.md`

#### Scenario: specs and design are covered {#verification/FR-1395/S2}
- **GIVEN** the remote of S1 and a branch `draft/y` that changes `openspec/changes/a/specs/testing/spec.md` and `openspec/changes/a/design.md`
- **WHEN** the branch is pushed
- **THEN** the push is refused naming both paths

#### Scenario: a draft's own files pass {#verification/FR-1395/S3}
- **GIVEN** the remote of S1 and a branch `draft/z` that changes only the new change `b` and `openspec/changes/a/tasks.md`
- **WHEN** the branch is pushed
- **THEN** the openspec check passes
