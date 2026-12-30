# SCR-004: `coding-loop/FR-037/S3` and `coding-loop/FR-054/S3` test the reviewer and `accept` of another change

Status: accepted

Recommended: accept; both scenarios move to `review-and-land-a-finished-change`, and `coding-loop/FR-054/S3` keeps its rule on `decide`.

## Trigger

Signature: missing dependency
Criterion: `coding-loop/FR-037/S3`, `coding-loop/FR-054/S3` (tasks 1.4 and 1.5)
Iterations affected: none; found while closing the change on 2026-12-30

## Current text

> **GIVEN** a change request of a `contained` change that a reviewer
> rejected twice [...] it lists the run with the reason "rejected twice"

> **GIVEN** a `critical` change waiting for a person's `accept`
> **WHEN** a chat calls `accept` for it with `--by orchestrator`

## Why the loop cannot satisfy it

The reviewer that decides a change request is `coding-loop/FR-035` and
`accept` is `coding-loop/FR-043`; both live in the open change
`review-and-land-a-finished-change`, and main has neither. There each has
its own scenario for the same fact: `coding-loop/FR-035/S3` ("rejected
twice") and `coding-loop/FR-043/S5` ("the orchestrator cannot accept").
On main every change request goes to the person, whatever its change's
radius, until that reviewer exists.

The rest of both requirements holds on main: `inbox_test.exs` proves
`coding-loop/FR-037/S1` and `S2` and `coding-loop/FR-054/S1`, `S2`, `S4`
and `S5`; the staging half of `S1` is `staging_test.exs` ("a failed
deploy", its item is addressed to the orchestrator).

## Fault layer

Spec

## Proposed replacement

`coding-loop/FR-037/S3` goes from this change (it is in no contract row);
`coding-loop/FR-035/S3` holds its fact.

`coding-loop/FR-054/S3`:

> - **GIVEN** an open item addressed to the person
> - **WHEN** a chat calls `decide` for it with `--by orchestrator`
> - **THEN** the call is refused naming the escalation entry, and the item still waits

`coding-loop/FR-206/S4` already proves it in `item_decision_test.exs`.
`coding-loop/FR-054` gains one sentence: "Until a reviewer decides change
requests (`coding-loop/FR-035`), each one SHALL be the person's."

## Behavior change?

**NO**

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml
- [x] tasks.md (tasks 1.4 and 1.5 can be ticked on acceptance)

## Alternatives considered

- Wait for `review-and-land-a-finished-change`. Rejected: every change
  that waits on this one would wait on that one too, for two scenarios it
  proves itself.

## Decision

By: orchestrator
Date: 2026-12-30
Rationale: Accepted under grants 1 and 13: both facts keep a scenario of their own in the change that builds the reviewer; until then each change request stays the person's.
