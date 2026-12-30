# SCR-001: coding-loop/FR-012/S4 ends the loop with exit 75 where FR-1511 parks it

Status: accepted

Recommended: accept; FR-1511 stands and FR-012/S4 is modified so an expired heavy-seat wait of a gate check parks the loop `waiting` instead of exiting 75.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-012/S4`, `coding-loop/FR-1511`
Iterations affected: 1 (lane default-the-framework-rows-of-a-product-gate, task 2.2)
Cost to date on this criterion: $0.00

## Current text

> When it runs out the loop SHALL record the wait as a run event naming
> what held it, keep its branch, and exit with status 75, and its unit
> (`coding-loop/FR-262`) SHALL start it again from that branch.

and S4: "each records one event naming what held it, keeps its branch, and exits 75".

## Why the loop cannot satisfy it

`coding-loop/FR-1511` (this change) says a loop whose gate wait for the
heavy seat runs out SHALL park as `waiting` and SHALL NOT end with exit 75.
Both cannot hold for the gate check case of FR-012/S4. On the 217 host the
exit 75 left loops that needed a manual rerun (proposal, "Why").

## Fault layer

Spec

## Proposed replacement

FR-012 keeps the 60-minute bound and the exit 75 of a turn slot wait and
of the heavy-run slot's own run (`Gatehouse.HeavyRun.hold/3`); a gate
check whose heavy-run wait ran out records `wait_ran_out` on `heavy_run`,
keeps its branch and parks the loop `waiting` on the seat
(`coding-loop/FR-1511`). The full text is the MODIFIED `coding-loop/FR-012`
in `specs/coding-loop/spec.md` of this change.

## Behavior change?

**YES**

The gate check case of S4 parks instead of exiting 75; the turn slot and
heavy-run slot cases read as before.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [x] specs/coding-loop/spec.md (MODIFIED `coding-loop/FR-012`)
- [x] tasks.md (2.2 implements the replacement)
- [x] tests: `bounded_wait_test.exs` S4's gate check case asserts the park
  (commit with `Test-Rewrite: bounded_wait_test.exs`);
  `restart_session_test.exs` (FR-287) exits 75 from its scripted check, as
  the heavy-run case no longer exits

## Alternatives considered

- Keep exit 75 and let the unit restart the loop. Rejected: a loop with no
  unit (a `run --from` by hand) needed a manual rerun, the cause of FR-1511.

## Decision

By: orchestrator
Date: 2026-12-03
Rationale: accepted by the orchestrator, standing grant item 12, 2026-12-03; FR-1511 stands and FR-012/S4 is modified as proposed.
