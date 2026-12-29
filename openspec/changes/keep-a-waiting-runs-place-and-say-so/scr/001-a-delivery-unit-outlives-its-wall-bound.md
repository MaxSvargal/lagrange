# SCR-001: a delivery unit's `RuntimeMaxSec` at the wall bound ends a delivery for its waits

Status: accepted

Recommended: accept; replace the sentence and the figure below in `hand-an-answer-back-to-the-watch`.

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-1976`, `coding-loop/FR-1976/S2`, against `coding-loop/FR-12304`
Iterations affected: 1 (run ee2b5508, ended on 2026-12-28 at 18:48Z although most of its time was waits)
Cost to date on this criterion: not measured

## Current text

`coding-loop/FR-1976`: "any delivery older than `loop: [delivery_wall_minutes:]` (default 180)" and "Each delivery unit SHALL carry the wall bound as its `RuntimeMaxSec`." S2: "each unit started with `RuntimeMaxSec=10800`".

## Why the loop cannot satisfy it

systemd counts the whole life of the unit. With `RuntimeMaxSec` at the wall bound it ends a delivery that waited for a check seat, whatever the watch counts.

## Fault layer

Spec

## Proposed replacement

- "any delivery that worked longer than `loop: [delivery_wall_minutes:]` (default 180), its waits for a check seat not counted (`coding-loop/FR-12304`)"
- "Each delivery unit SHALL carry twice the wall bound as its `RuntimeMaxSec`."
- S2: "each unit started with `RuntimeMaxSec=21600`"

## Behavior change?

**YES**

A hung delivery on a host without a running watch ends after 360 minutes, not 180. With a watch, a delivery that did not wait still ends at 180.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] specs/coding-loop/spec.md of `hand-an-answer-back-to-the-watch`
- [ ] design D6 of the same change
- [x] test of `coding-loop/FR-1976/S2` (`watch_delivery_bound_test.exs` asserts 21600)

## Alternatives considered

- Extend the unit while it waits (`EXTEND_TIMEOUT_USEC`): rejected, it needs a `Type=notify` unit, which D6 rejects.
- No `RuntimeMaxSec`: rejected, a hung delivery without a watch would never end.

## Decision

By: orchestrator (standing permission 12)
Date: 2026-12-29
Rationale: systemd cannot tell a wait from work, so a unit bound equal to the wall bound ends deliveries that only waited for a check seat. The watch keeps the bound of 180 minutes of work; the unit bound stays as the last stop on a host without a watch.
