# SCR-001: S4 says a commit over a red verdict on the base is refused, the hook warns

Status: accepted

Recommended: accept the text the hook follows since the owner decision of 2026-12-18.

## Trigger

Signature: contradiction
Criterion: `testing/FR-2063/S4`
Iterations affected: 0 (found red on main, 2026-12-29)
Cost to date on this criterion: $0.00

## Current text

> - **THEN** the hook refuses it naming the red commit

## Why the loop cannot satisfy it

`relax-hygiene-refusals-to-warnings` changes `testing/FR-1033/S2`: the commit is made and the hook warns. Commit a5a1add59f built that. S4 states the older behaviour of the same hook on the same branch, so both cannot hold.

## Fault layer

Spec

The requirement's own sentence sends the base branch to `testing/FR-1033`; only the scenario repeats its old outcome.

## Proposed replacement

> - **THEN** the commit is made and the hook's warning names the red commit and its failed step

## Behavior change?

**NO**

The hook already warns. The text follows it.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [ ] contract.yaml
- [x] specs/testing/spec.md (after acceptance)
- [ ] tasks.md (regenerate, do not hand-patch)
- [x] tests for `testing/FR-2063/S4`

## Alternatives considered

Make the hook refuse again. Rejected: it undoes the owner decision of 2026-12-18.

## Decision

By: orchestrator
Date: 2026-12-29
Rationale: The text follows what the hook has done since a5a1add59f; contained, no behaviour change (standing permission 1).
