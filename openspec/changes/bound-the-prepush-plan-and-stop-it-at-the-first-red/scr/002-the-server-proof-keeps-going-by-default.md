# SCR-002: the server proof keeps going by default

Status: accepted

Recommended: accept; the living requirement already says so since the owner's decision of 2026-12-04.

<!-- Written by the orchestrator that detected the problem. -->

## Trigger

Signature: contradiction
Criterion: `deployment/FR-257`
Iterations affected: 0
Cost to date on this criterion: $0.00

## Current text

> The play SHALL write `PREPUSH_KEEP_GOING` from
> `lagrange_loop_keep_going` (default 0), and `lagrange-prepush` SHALL
> start its unit with `GATEHOUSE_KEEP_GOING` set to that value, or to 0
> when the file holds none, so a red proof stops at its first failure
> (`testing/FR-1073`, `testing/FR-1302`).

## Why the loop cannot satisfy it

`keep-a-prepush-going-and-stream-each-red` (owner, 2026-12-04) set the
default to 1, and its text is the living `deployment/FR-257`. This
change's delta was written before it. Archived as it stands, the delta
would put the old default back into the living text while the host role
and its tests hold the new one. The proposal already marks the stop as
superseded; only the delta and three lines of the design were left.

## Fault layer

Spec

## Proposed replacement

The body and the scenarios S1 to S4 of the living `deployment/FR-257`,
word for word.

## Behavior change?

**NO**

The host role, its tests and the living text already keep going by
default.

## Blast radius

contained
Capabilities affected: deployment

## Downstream regeneration required

- [ ] contract.yaml (none: the scenario ids stay)
- [x] specs/deployment/spec.md (`deployment/FR-257`)
- [x] design.md (D1 and the migration plan) and proposal.md
- [ ] tests (none: they hold the living text)

## Alternatives considered

- Withdraw `deployment/FR-257` from this change. Rejected: its contract
  names the four scenarios, and a contract edit is a person's step that
  changes nothing here.

## Decision

By: orchestrator
Date: 2026-12-30
Rationale: a text correction to a decision the owner took on 2026-12-04; no behaviour changes (standing grant 1).
