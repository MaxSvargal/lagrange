# SCR-001: gates/FR-006 renumbered to gates/FR-014; same requirement, same scenarios

Status: superseded

Superseded 2026-11-24 by person (owner: apply all proposals)

Recommended: accept; run the re-approval named under Downstream regeneration, which moves `proposed/contract.yaml` over `contract.yaml`.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: contradiction
Criterion: `gates/FR-006` (claimed by two approved changes)
Iterations affected: 0 (raised in the merge of `lane/standards` into `lane/land-2`)
Cost to date on this criterion: $0.00

## Current text

> ### Requirement: `gates/FR-006` - every repository has one four-rung ladder with the same names

## Why the loop cannot satisfy it

`scan-changed-projects-with-sobelow-at-precommit` is on the base branch
and holds `gates/FR-006` for the `:sobelow` step; this change was approved
on another lane under the same id. `mix openspec.ids.check` fails on the
merged tree, and the lane may not edit the approved `contract.yaml` to
move. The coordinator decided that the sobelow change keeps the id and this
change takes `gates/FR-014`, the next free `gates` id, reserved with
`mix openspec.id.next gates` on this branch.

## Fault layer

Spec

The id is a spec-level name; the requirement text, the scenarios and the
tests do not change.

## Proposed replacement

> `gates/FR-006` becomes `gates/FR-014` in this change: the requirement
> heading, the scenario anchors `S1` to `S3`, the task that names them, the
> proposal, the `coding-loop` delta that cites it, and the proposed
> contract. `gates/FR-007` to `gates/FR-009` and `coding-loop/FR-161` to
> `FR-163` keep their ids. The one outside citation that means the ladder,
> `report-cost-speed-and-quality-each-week/design.md` (D11), is updated; the
> measurement heading in `docs/measurements/2026.md` means the sobelow step
> and keeps `gates/FR-006`.

## Behavior change?

**NO**

Both wordings state the same four-rung ladder with the same three
scenarios, bound to the same tests (`ladder_test.exs`). Only the
identifier changes, so no observable behavior of the system differs.

## Blast radius

contained
Capabilities affected: gates, coding-loop

## Downstream regeneration required

- [x] contract.yaml (as `proposed/contract.yaml`; the person applies it with `mix gatehouse.openspec.approve give-every-repository-one-gate-ladder-and-lane-worker --reapprove --commit`)
- [x] specs/gates/spec.md
- [x] tasks.md (ids edited in place; no task added, removed or reworded)
- [ ] tests for `gates/FR-014/S1` to `S3` (none written yet; task 1.1 writes them under the new id)

## Alternatives considered

- Renumber the sobelow change instead. It is also approved and already on
  the base branch, so its tests and measurement note would move too.
  Rejected.
- Edit `contract.yaml` in place. It is the bypass the read-only rule
  exists to stop. Rejected.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: superseded; the approval 2a69e739a3 (2026-11-07) already holds gates/FR-014/S1 to S3 in contract.yaml, and the spec delta, tasks 1.1 and 7.1 and the coding-loop delta name gates/FR-014; no proposed/contract.yaml is left to move.
Superseded-by: commit 2a69e739a3 (Approve give-every-repository-one-gate-ladder-and-lane-worker)
