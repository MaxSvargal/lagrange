# SCR-001: verification/FR-1158..1162 were taken on main by other changes

Recommended: accept the renumbering below: FR-1158..1162 become FR-1167..1171 everywhere in this change; behaviour NO.

Status: accepted
Covers: openspec/changes/turn-each-fixed-failure-into-a-guard/specs/verification/spec.md

## Trigger

Signature: contradiction
Criterion: `verification/FR-1158`
Iterations affected: 0 (found while landing the change)
Cost to date on this criterion: $0.00

## Current text

> ### Requirement: `verification/FR-1158` - a failure class has a derived key

The change adds `verification/FR-1158` to `verification/FR-1162`.

## Why the loop cannot satisfy it

Other changes archived on `main` since this change was drafted hold
`verification/FR-1158` to `verification/FR-1162`. Two requirements with
one id cannot both be archived.

## Fault layer

Plan

## Proposed replacement

| Old id | New id |
| --- | --- |
| `verification/FR-1158` | `verification/FR-1167` |
| `verification/FR-1159` | `verification/FR-1168` |
| `verification/FR-1160` | `verification/FR-1169` |
| `verification/FR-1161` | `verification/FR-1170` |
| `verification/FR-1162` | `verification/FR-1171` |

Scenario ids follow their requirement (`verification/FR-1167/S1`, ...).
The new ids were claimed with `mix openspec.id.next --claim`. No other
text changes.

## Behavior change?

**NO**

Only requirement and scenario ids change. Wording, scenarios, tasks and
the contract entries keep their meaning.

## Blast radius

contained
Capabilities affected: verification

## Downstream regeneration required

- [x] contract.yaml
- [x] specs/
- [x] tasks.md
- [x] design.md
- [ ] tests

## Alternatives considered

- Renumber the other changes. Rejected: they are archived.

## Decision

By: orchestrator
Date: 2026-11-09
Rationale: Accepted under perm 1 of ~/.claude/standing-permissions.md:
only ids change, no behaviour. Applied in 80f853a93.
