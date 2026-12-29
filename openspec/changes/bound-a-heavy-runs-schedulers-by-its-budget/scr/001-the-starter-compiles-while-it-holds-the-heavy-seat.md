# SCR-001: the starter of a prepush asks for the scheduler flags while it holds the heavy seat, and the question can build the tree

Status: accepted

Recommended: accept the replacement: the unit asks for its own flags within a bound and else keeps the default flags.

## Trigger

Signature: contradiction
Criterion: `testing/FR-1478/S1`
Iterations affected: 0 (found on the check host, 2026-12-29)
Cost to date on this criterion: $0.00

## Current text

> The starter SHALL put `+S N:N` in the `ERL_AFLAGS` of the gate's own VM and SHALL pass the seats on to it, so every child VM gets the same N.

## Why the loop cannot satisfy it

`lagrange-prepush` asked `mix gatehouse.vm_flags` in the clone before it
started the unit. On a clone with new dependencies that call built the whole
tree while the run held the heavy seat, outside the unit: no time limit, no
log, no memory group. One prepush held its seat for over 20 minutes with no
unit.

## Fault layer

Spec

The text makes the starter responsible for the flags, so the call stands
before the unit.

## Proposed replacement

> The gate's own VM SHALL carry `+S N:N` in its `ERL_AFLAGS`, and the
> starter SHALL pass the seats on to it, so every child VM gets the same N.
> Nothing that compiles SHALL run between taking a seat and starting the
> unit. `lagrange-prepush` SHALL ask for the flags inside the unit, for at
> most `LAGRANGE_PREPUSH_FLAGS_S` seconds (60). Without an answer the run
> SHALL keep the default flags and its log SHALL say so in one line.
>
> #### Scenario: the flags command never answers {#testing/FR-1478/S4}
> - **GIVEN** a clone whose `mix gatehouse.vm_flags` never ends
> - **WHEN** `lagrange-prepush` starts a run
> - **THEN** the unit starts at once, the gate runs with the default flags after the bound, and the run's log names the missing answer

## Behavior change?

**YES**

A run whose flags do not come in time uses the default flags, so it can take
more schedulers than its share. Before, it waited without a bound.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/testing/spec.md
- [ ] tasks.md (regenerate, do not hand-patch)
- [ ] tests for `testing/FR-1478/S1`, `testing/FR-1478/S4`

## Alternatives considered

- Compute the flags in shell. Rejected: a second copy of
  `Gatehouse.Budget.Schedulers`.
- Keep the call before the unit and only bound it. Rejected: a compile would
  still hold the seat outside the unit's memory group.

## Decision

By: orchestrator
Date: 2026-12-29
Rationale: Nothing may compile between taking a seat and starting the unit; measured 20 minutes of a held seat.
