# SCR-001: may a tests-only amendment replace an approved test it only adds to?

Status: proposed

Recommended: keep `verification/FR-1117/S2` as it is; a product amends an approved test with a proposed contract beside it.

## Trigger

Signature: a product's rule differs
Criterion: `verification/FR-1117/S2`
Iterations affected: 0

## Current text

> It SHALL refuse the change, moving nothing, when a file is not named by the contract or when its target already exists.

## Why the loop cannot satisfy it

A product asks that `proposed/contract/a_test.exs` alone, with one test added to the approved `contract/a_test.exs`, moves under the comparison of `verification/FR-1212`. `main` refuses it with `approve.late_test`. This change may only tighten the approval, so it builds nothing here.

## Fault layer

Spec

## Proposed replacement

If the owner wants it: "or when its target already exists and the comparator does not judge the replacement additive".

## Behavior change?

**YES**, only with the replacement: an additive tests-only amendment would pass where it is refused today.

## Blast radius

contained
Capabilities affected: verification

## Alternatives considered

- Copy the approved `contract.yaml` unchanged to the proposed path: works on `main` today, and the comparator judges both files.

## Decision

By:
Date:
Rationale:
