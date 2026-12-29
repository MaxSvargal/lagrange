# SCR-001: one alert for all wasteful sessions of a day

Status: accepted

Recommended: accept; the pass opens one item, not one per session.

## Trigger

Signature: the requirement as written floods the inbox
Criterion: `coding-loop/FR-1668/S1`, `coding-loop/FR-1668/S3`
Iterations affected: 0
Cost to date on this criterion: $0.00

## Current text

"The health pass SHALL find `waste:SESSION` for each session recorded in the
last 24 hours" past a bound, and "`waste-draft:NAME` for each draft".

## Why the loop cannot satisfy it

It can, and does harm by it. On the loop host the pass of 05:20 opened 58
items on 2026-12-29, 45 on 2026-12-28, 77 on 2026-12-27 and 110 on
2026-12-26. Nobody acts on one session after it ended; the cause is common to
many. Between them a failed unit, a timer that stopped and a question of a run
were hard to see.

## Fault layer

Spec

## Proposed replacement

The text of `coding-loop/FR-1668` in this change: one `waste:sessions` with the
count, the count per bound and the costliest three; one `waste:drafts` with
each class once. The full list stays in `mix lagrange.loop metrics --waste`.

## Behavior change?

**YES**

The orchestrator reads one item a day in place of about fifty.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [x] specs/coding-loop/spec.md
- [x] tests for `coding-loop/FR-1668/S1` to `S3`
- [ ] contract.yaml: no edit, the scenario ids and test paths stay

## Alternatives considered

- Raise the bounds: rejected, the figures of the table would lose sessions that matter.
- Close the items after a day: they already are; the flood comes back each morning.

## Decision

By: orchestrator (standing permission 12; owner 2026-12-28: "you must see everything in the inbox and react to problems at once")
Date: 2026-12-29
Rationale: the inbox is for what somebody acts on; one item with the count and the costliest sessions leads to the same act.
