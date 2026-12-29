# SCR-002: a whole check holds a lane-gate seat while it waits in the heavy queue

Status: proposed

Recommended: accept the replacement: a heavy claim that waits enters the heavy queue first and takes its seat when the queue admits it.

## Trigger

Signature: contradiction
Criterion: `deployment/FR-560/S1`
Iterations affected: 0 (found on the check host, 2026-12-28)
Cost to date on this criterion: $0.00

## Current text

> It SHALL take a seat under the seat rules that stand [...] and run the gate inside `mix gatehouse.heavy`, whose queue admits it under the ceiling

## Why the loop cannot satisfy it

The text asks for the seat first and the wait second. So a `prepush`, or a
step of class `land` or `main`, holds a seat for up to
`LANE_GATE_LOAD_WAIT_S` while it does no work. The seat is refused to every
light run meanwhile. SCR-001 took the steps of class `lane` out of the queue;
these three kinds are the rest.

## Fault layer

Spec

`mix gatehouse.heavy` runs from the clone of the seat, so no entry can ask the
queue before it holds one.

## Proposed replacement

> An attached heavy claim with `--wait` SHALL ask for its place in the heavy
> queue before it claims a seat, and SHALL hold no seat while it waits there.
> When the queue admits it, it SHALL take the next free seat ahead of every
> claim of its class or a lower one, and SHALL give its place back when it
> ends without a seat.

## Behavior change?

**YES**

The order of landings follows the heavy queue, not the arrival at the seats. A
light run finds the seat that a waiting check held before.

## Blast radius

coupled
Capabilities affected: deployment, testing

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/deployment/spec.md
- [ ] tasks.md (regenerate, do not hand-patch)
- [ ] tests for `deployment/FR-560/S1`, `deployment/FR-560/S2`, `deployment/FR-561/S1`

## Alternatives considered

- Wait at the door until the host has room, then claim. Rejected as the whole
  answer: it covers the waits for cost, memory and IO, not the wait behind
  another heavy run, and a run can lose its turn to a later one.
- Add a seat. Rejected: the next waiting check takes it too.

## Decision

By:
Date:
Rationale:
