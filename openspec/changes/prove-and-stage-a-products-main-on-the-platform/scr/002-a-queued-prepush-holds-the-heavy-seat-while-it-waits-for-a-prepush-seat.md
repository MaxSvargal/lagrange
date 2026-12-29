# SCR-002: `deployment/FR-361` lets a queued prepush hold the heavy seat while it waits for a prepush seat

Status: accepted

Recommended: accept the replacement: a run without a prepush seat gives its heavy seat back and stays queued.

## Trigger

Signature: contradiction
Criterion: `deployment/FR-361/S1`
Iterations affected: 0 (found on the check host, 2026-12-28)
Cost to date on this criterion: $0.00

## Current text

> A run refused for want of a seat SHALL be queued, not refused.
>
> **THEN** it prints a queue id, starts when a seat frees, runs in `prepush.slice`, and on green the pass for SHA is recorded and a green verdict row exists

## Why the loop cannot satisfy it

The text does not say which of two seats a queued run may hold. The queue
admitted a run to the host's one heavy seat, and the admitted run then
waited for a prepush seat. Both prepush seats were taken, and the run on
one of them waited for the same heavy seat in its `affected` step. Neither
could go on for three hours. The test of S1 asserted that order.

## Fault layer

Spec

The code did what the scenario's test asked for. The text allows it.

## Proposed replacement

> A run refused for want of a seat SHALL be queued, not refused. No run
> SHALL hold a heavy seat while it waits for a prepush seat: an admitted run
> that finds every prepush seat taken SHALL give its heavy seat back and
> SHALL go back to the queue in its old place, its ticket naming the reason.
> A run without room SHALL NOT keep a run of another command from the seat,
> and SHALL start before a later run of its own command.
>
> #### Scenario: a run without a prepush seat holds no heavy seat {#deployment/FR-361/S3}
> - **GIVEN** a host with one heavy seat and every prepush seat taken
> - **WHEN** the queue admits a prepush
> - **THEN** its ticket is queued again with the reason, the heavy seat is free for a run that holds a prepush seat, and the prepush starts when a prepush seat frees

## Behavior change?

**YES**

The heavy seat is free while a prepush waits for a prepush seat. What the
person who started the prepush sees stays: a queue id, then a run.

## Blast radius

coupled
Capabilities affected: deployment

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/deployment/spec.md
- [ ] tasks.md (regenerate, do not hand-patch)
- [ ] tests for `deployment/FR-361/S1`, `deployment/FR-361/S3`

## Alternatives considered

- Take the prepush seat before the ticket is queued. Rejected: a waiting
  run would then hold a prepush seat for as long as the queue is long.
- Raise the count of heavy runs. Rejected by the owner, and it only moves
  the point at which the two waits meet.

## Decision

By: orchestrator
Date: 2026-12-29
Rationale: It removes the mutual wait of two runs over two seats, measured at three hours.
