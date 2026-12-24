# SCR-002: Swap nobody pages holds every start on a host with free memory

Status: accepted

Recommended: a) subtract the swap in use only while memory pressure `some avg60` is at or over 5.

## Trigger

Signature: contradiction
Criterion: `testing/FR-9330`
Iterations affected: RESHER loop 33e800b5 (change 106, answered) and 42fbed20 (change 207) on 2026-12-24
Cost to date on this criterion: 0 tasks closed per hour on the RESHER loop, its turns waiting on "7455 MB available less 8191 MB of swap in use and the reserve 4096 MB, under the 1536 MB of a turn"

## Current text

> `MemAvailable` less the swap in use and a 4096 MB reserve under the kind's MB.

S1: "9000 MB available with 6400 MB of swap in use".

## Why the loop cannot satisfy it

Linux leaves a page in swap until something touches it, so swap stays in use
for days after the shortage that filled it. The host of 2026-12-24 had 8191 MB
of swap in use, 0 pages swapped out per second, memory pressure `some avg60`
0.57 and 11 GB available. By the text no turn fits there until a person
empties the swap, though nothing pages.

## Fault layer

Spec

## Proposed replacement

a) "`MemAvailable` less a 4096 MB reserve, and less the swap in use while memory
   pressure `some avg60` is at or over 5, under the kind's MB." S1 names "9000 MB
   available with 6400 MB of swap in use at memory pressure 12.4". New scenario
   S4: 7455 MB available and 8191 MB of swap in use; at memory pressure 0.57 a
   turn starts, at 5.00 it is held and the reason names the swap and the pressure
   (`test/gatehouse/heavy_run/room_test.exs`).
b) Leave the text; a person empties the swap of a host by hand.

## Behavior change?

**YES**

A start goes on beside swap nobody pages. A thrashing host still refuses: its
pressure counts the swap, and a turn also waits on any page swapped out over one
second (`coding-loop/FR-1922`). Already in lane lgturns-1224 by the owner's order
of 2026-12-24.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/testing/spec.md
- [ ] tests for `testing/FR-9330/S1` and S4

## Alternatives considered

Pages swapped in and out per second from `/proc/vmstat`: a single page read back
from swap, 11 to 350 a second on the calm host, is no shortage, and the bound
would depend on the disk. Memory pressure measures the time lost to it.

## Decision

By: orchestrator, under grant 13 of 2026-11-14
Date: 2026-12-24
Rationale: Option a). Swap that nobody pages is no shortage; while memory pressure is at 5 or more it still counts, so a real shortage holds starts as before.
