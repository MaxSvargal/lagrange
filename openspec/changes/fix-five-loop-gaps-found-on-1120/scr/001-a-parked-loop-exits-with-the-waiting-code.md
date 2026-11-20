# SCR-001: FR-606/S1 says the loop exits 0, and a loop that ends `waiting` exits 10

Status: accepted

Recommended: accept; S1 and the requirement say the loop ends with the waiting code of `coding-loop/FR-236` instead of 1, which is what the refusal used to cost.

<!-- Written by the agent of lane loop-gaps-runner-1120, 2026-11-20, while implementing task 1.1. -->

## Trigger

Signature: infeasible-as-written
Criterion: `coding-loop/FR-606/S1`
Iterations affected: task 1.1 of this change
Cost to date on this criterion: $0.00

## Current text

> - **THEN** the loop ends `waiting` and exits 0, the run is `waiting` with an ask holding the hook's refusal line and `subject:`, ...

and in the requirement: "without raising and without ending its process non-zero".

## Why the loop cannot satisfy it

`Lagrange.Loop.Runner.exit_code/1` maps the outcome `waiting` to 10, and
`coding-loop/FR-236/S2` tests that a parked task ends "loop ended:
waiting, exit 10". A loop whose task parks on a refused commit ends
`waiting` like any other park, so it exits 10, not 0. Making it exit 0
would give one kind of park a different code from the rest and break
FR-236/S2. The gap the requirement closes is the exit 1 of a raised
`MatchError`, which the watch's unit reaps as `failed`.

## Fault layer

Spec

S1 wrote "exits 0" for "does not crash"; the waiting code is not 0.

## Proposed replacement

> - **THEN** the loop ends `waiting` with its exit code 10 (`coding-loop/FR-236`), not a crash, the run is `waiting` with an ask holding the hook's refusal line and `subject:`, ...

And in the requirement text, "without raising and without ending its
process non-zero" reads "without raising, so its process ends with the
waiting code of `coding-loop/FR-236`".

## Behavior change?

**NO**

The test asserts the `loop_ended` event's exit equals
`Runner.exit_code(:waiting)`; the code already parks this way.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [x] specs/coding-loop/spec.md of this change: the replacement above for FR-606 and its S1
- [x] contract.yaml: none; the scenario id stays
- [x] tasks.md: none

## Alternatives considered

- A: exit 0 for a park on a refused commit only. Rejected: one park
  outcome with two exit codes, and FR-236/S2's line would differ by cause.

## Decision

By: person
Date: 2026-11-20
Rationale: as recommended
