# SCR-001: Lagrange's `.gatehouse.exs` names no cheap steps, and a lane may not edit it

Status: proposed

Recommended: apply `person/001-name-the-cheap-steps.patch` when the lane lands

## Trigger

Signature: contradiction
Criterion: gates/FR-082
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

> run each check of the product's `cheap:` list there

Task 1.1: "set Lagrange's in `./.gatehouse.exs`"

## Why the loop cannot satisfy it

`.gatehouse.exs` is read-only for a lane, so the list of task 1.1 cannot be set in its commit. Until it is set, `mix gatehouse.handback --cheap` runs the parse check, `compile`, `format`, `credo` and `migrations`, and not `openspec.check`, the class behind trains 23, 30 and 33.

## Fault layer

Task

The task names a file outside what a lane may write.

## Proposed replacement

> handback: [cheap: ["openspec.check", "ash_codegen", "ash sync", "ceilings"]]

## Behavior change?

**YES**

A lane's push then also waits for these four steps on its merge.

## Blast radius

contained
Capabilities affected: gates

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/<capability>/spec.md
- [ ] tasks.md (regenerate, do not hand-patch)
- [ ] tests for <criterion ids>

None: the requirement and its tests stand.

## Alternatives considered

A default list in `Gatehouse.StaticCheck`: a product without one of these steps would be refused for a name it does not have.

## Decision

By:
Date:
Rationale:
