# SCR-001: an early stage on a free seat delays every green run

Status: accepted

Recommended: option 1, run the early stage only when the run would wait for a seat, as built in task 1.1.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: contradiction
Criterion: `testing/FR-1318` against `testing/FR-1308/S5`
Iterations affected: 0 (found while building task 1.1, 2026-11-17)
Cost to date on this criterion: $0.00

## Current text

> A prepush SHALL, before it takes or waits for a product seat or a host
> seat, run the steps of its cheap stage (`testing/FR-1309`) whose
> prerequisites all lie in the stage, holding no seat.

`testing/FR-1308/S5`:

> **GIVEN** a prepush whose cheap steps all pass
> **WHEN** it runs, and the same tree runs with `GATEHOUSE_CHEAP_STOP=0`
> **THEN** every step outside the cheap stage starts within 1 s of its start in the second run

Design D1: "`Gatehouse.Gates.main/3` runs the early cheap stage, then
enters `hold/3` only when it is green." Risks: "The early stage runs while
a seat is free too".

## Why the loop cannot satisfy it

Both cannot hold for a green run on a free seat. Under `testing/FR-1318`
as written, the expensive steps (`compile`, `affected`) start only once
the early stage has ended, so they start up to the cheap stage's length
(up to 60 s) later than with `GATEHOUSE_CHEAP_STOP=0`, which runs no early
stage; `gates_cheap_stop_test.exs` S5 then sees `compile` start after 3
landings, not 0. `stop-a-prepush-at-its-first-cheap-red` D2 rejected that
delay on purpose ("it adds up to 60 s to every green run").

The proposal's first bullet already reads the narrower way: "A prepush
that would otherwise wait for a host seat first runs the steps of the
cheap stage".

## Fault layer

Spec

Two approved texts conflict; no code meets both for a run whose seat is
free.

## Proposed replacement

Option 1 (recommended, built in task 1.1):

> A prepush that would wait for a product seat or a host seat SHALL,
> before it waits, run the steps of its cheap stage (`testing/FR-1309`)
> whose prerequisites all lie in the stage, holding no seat. A prepush
> whose seats are free SHALL take them and run its cheap stage inside the
> seat as `testing/FR-1308` says.

"Would wait" is decidable: outside a heavy run, no seat of the product is
free, a live run holds an older arrival ticket, or every host seat is
held (`Gatehouse.HeavyRun.waits?/0`, which looks and takes no seat).

Option 2: keep `testing/FR-1318` as written and amend `testing/FR-1308/S5`
to measure each start from the moment the run holds its seat; every green
prepush then takes up to 60 s longer.

## Behavior change?

**YES**

Under option 1 a red cheap step on a run whose seat is free ends inside
the seat, as today, in about the same seconds; a run that would wait ends
before it waits. Under option 2 every green run waits for its early stage.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [x] specs/testing/spec.md (`testing/FR-1318` first sentence; option 2: `testing/FR-1308/S5`)
- [x] design.md (D1, the second risk)
- [ ] tests for `testing/FR-1308/S5` (option 2 only)

## Alternatives considered

- Run the early stage while the run waits for its seat, in parallel.
  Rejected: a seat freed mid-stage needs the stage's running steps handed
  to the seat run, a second scheduler for no measured gain.

## Decision

By: person (owner)
Date: 2026-11-17
Rationale: option 1 as recommended and built in task 1.1; a green run on a free seat keeps the start times of testing/FR-1308/S5.
