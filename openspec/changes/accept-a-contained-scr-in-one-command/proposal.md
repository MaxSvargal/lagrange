## Why

Accepting a contained SCR that changes behaviour takes the orchestrator five hand steps: edit the SCR's `Status:` and `## Decision`, apply the downstream edits, add a `contract.yaml` row for each new scenario, and commit the result as the person in a terminal tab with approval trailers (`## Evidence`). Since `bound-a-persons-instruction-to-what-it-covers` the commit-msg step refuses any hand-written `Approved-By:` line (`verification/FR-9140`) and names the three tasks that may write one; none of them covers an SCR. `mix gatehouse.needs_person --accept PATH` (`verification/FR-1121`, `packages/gatehouse_openspec/lib/mix/tasks/gatehouse.needs_person.ex:10`) marks an SCR accepted but does not touch `contract.yaml`, which `readonly` protects, and `mix gatehouse.instruct` refuses covers over `openspec/changes/*/contract.yaml` (`verification/FR-9137`). So the person step stalls on every contained SCR whose fix adds a scenario, or is done by hand around the gate.

## Evidence

- 2026-12-07..09, Lagrange orchestrator: each contained SCR with a new scenario needed a hand-edited `contract.yaml` row and a hand-written trailer commit in a terminal tab; after `verification/FR-9140` landed, the commit-msg step refused that commit with `approved_by_by_hand`.
- `openspec/changes/bound-a-persons-instruction-to-what-it-covers/specs/verification/spec.md` on c0e1f7a194: `verification/FR-9137` and `verification/FR-9140`.
- `packages/gatehouse_openspec/lib/mix/tasks/gatehouse.needs_person.ex` on c0e1f7a194: `--accept PATH` answers an SCR and writes no contract row.
- `packages/gatehouse/lib/mix/tasks/gatehouse.instruct.ex` on c0e1f7a194: the person-commit task, refused for an `agent` or `runner` actor.

## What Changes

- **`verification/FR-9147`: `mix gatehouse.openspec.scr.accept CHANGE --grant REF --reason TEXT`.** For each open SCR of CHANGE it checks that `Blast radius` is `contained`, marks it accepted with a `## Decision` naming the grant and the reason, adds a `contract.yaml` row for each scenario of the change's spec delta that the contract lacks (its test found by its scenario tag in the tree), and makes one commit with `Approved-By: person`, `Approval-Rule: grant`, `Person:`, `Grant: REF` and `Covers:` naming the SCR files and the contract. `readonly` passes `contract.yaml` for such a commit and nothing else it did not cover. A non-contained SCR, a scenario with no tagged test, or an `agent` or `runner` actor is refused, and nothing is written.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-9147` (added), beside `verification/FR-1121` (accepting an SCR), `verification/FR-9135` (the instruction commit) and `verification/FR-9139` (an approval opens its own contract).

## Non-Goals

- Applying an SCR's downstream edits to specs, design or tests: the lane or orchestrator makes those before the command runs.
- Accepting an SCR whose blast radius is not `contained`.
- Deciding an SCR by a standing rule without a person: that is `grow-a-contract-by-rule` (`verification/FR-1191`).
- Changing what `--narrow` approval covers (`verification/FR-1213`).

## Metric

- Contained SCRs accepted by a hand-written commit: every one in 2026-12-07..09; target 0.

## Impact

- `packages/gatehouse_openspec`: the task `gatehouse.openspec.scr.accept` and its module, reusing `ScrStatus` and the contract writer of `Gatehouse.OpenSpec.Approve`.
- `packages/gatehouse`: `Gatehouse.Base` counts an `Approval-Rule: grant` commit for `readonly` like a by-name approval, limited to its `Covers:`.
- `packages/gatehouse_openspec/test/gatehouse_openspec_scr_accept_test.exs` and `packages/gatehouse/test/gatehouse/readonly_approval_commit_test.exs`.

## Consumers

- The orchestrator's person step for a contained SCR: one command in a terminal tab instead of five hand steps.
  - Cost: the downstream edits must be committed first.
  - Escape hatch: `mix gatehouse.needs_person --accept PATH` and a by-name approval, as today.
