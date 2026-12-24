# SCR-001: a scope deferral signed `hold_by: owner` frees no dependent

Status: accepted

Recommended: accept; every `hold_by:` but `orchestrator` is the person's.

## Trigger

Signature: contradiction
Criterion: verification/FR-10634
Iterations affected: none in a loop; read from a product's tree on 2026-12-24
Cost to date on this criterion: not measured apart

## Current text

> A hold SHALL be a scope deferral when `hold_by:` is `person` or absent and `hold_kind:` is `scope`, or, with no `hold_kind:`, when `hold:` contains [...] "отложено владельцем" [...]

## Why the loop cannot satisfy it

That product signs its holds `hold_by: owner`: 23 changes, 13 of them scope deferrals
by their text ("отложено владельцем до v3"). `Lagrange.Loop.FileHold` reads every
word but `orchestrator` as the person, so the hold stands, while the roadmap
knows only `person`, so the same hold is no scope deferral and its dependents
wait on it for good. Two readers of one field disagree.

## Fault layer

Spec. The text names one spelling of the person.

## Proposed replacement

> A hold SHALL be a scope deferral when `hold_by:` is absent or any word but `orchestrator`, as the loop's own hold reads it, and `hold_kind:` is `scope`, or [as now]

## Behavior change?

**YES**

A dependent of a change deferred with `hold_by: owner` starts without it, as
one deferred with `hold_by: person` does now. S2 (an orchestrator's hold, a
fault) is unchanged.

## Blast radius

contained
Capabilities affected: verification

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/verification/spec.md
- [ ] tasks.md (regenerate, do not hand-patch)
- [x] tests for verification/FR-10634/S1 (`owner_deferral_test.exs`, on this branch)

## Alternatives considered

Rewrite the field in the product's 23 changes: rejected, since the next
deferral written `owner` would hold again and nothing reports it.

## Decision

By: orchestrator, under grant 12 of 2026-11-13
Date: 2026-12-25
Rationale: two readers of one field must agree; every hold_by but orchestrator is the person's.
