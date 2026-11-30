# SCR-004: `verification/FR-1242` makes more calls in precommit than the sibling draft's `verification/FR-1239`

Status: accepted

Recommended: accept as implemented on `lane/derive2b-1125`; an action two or more of whose dimensions vary makes the covering array's calls in precommit, and an action only one of whose dimensions varies keeps the sibling's one call per decision, since it has no pair of varying values.

## Trigger

Signature: contradiction
Criterion: `verification/FR-1242/S1`, against `verification/FR-1239/S1` of `derive-a-products-tests-from-its-declarations` (draft)
Iterations affected: 0 (found while implementing task 5.2)
Cost to date on this criterion: $0.00

## Current text

`verification/FR-1242`:

> precommit SHALL check `Ash.can?` for every cell and SHALL make real calls
> for a strength-2 covering array of the dimensions: every pair of values of
> any two dimensions appears in at least one real call.

The sibling's `verification/FR-1239/S1`:

> **GIVEN** an action with six actor kinds, four allowed and two refused
> **THEN** six `Ash.can?` checks run and two real calls run

## Why the loop cannot satisfy it

With six actor kinds, one tenant state, one row state and one input class, a strength-2 array over all four dimensions holds every (kind, state) pair, so six calls. The sibling's scenario asks for two. Both tests stand in `lagrange_resource`.

## Fault layer

Spec

## Proposed replacement

Add to `verification/FR-1242`: "An action fewer than two of whose dimensions have two values or more has no pair to cover; `verification/FR-1239` decides its calls."

The sibling's `verification/FR-1239` then reads "for one cell per action and decision where fewer than two dimensions vary, else as `verification/FR-1242` says".

## Behavior change?

**NO** for this change's scenarios; **YES** for the sibling's requirement text, which a person decides.

## Blast radius

contained
Capabilities affected: verification

## Downstream regeneration required

- [x] specs/verification/spec.md (one sentence)
- [x] none of contract.yaml, tasks.md, design.md

## Alternatives considered

- Six calls for the degenerate case, and the sibling's test changed. Rejected: a lane does not loosen another change's test, and a single varying dimension has no interaction to find.

## Decision

By: person (accept.sh of lane derive2c-1125)
Date: 2026-11-25
Rationale: option A, as implemented: a single varying dimension has no pair, so the sibling's one call per decision stands for it. Downstream edits applied in the same commit, the sibling's text in the next.
