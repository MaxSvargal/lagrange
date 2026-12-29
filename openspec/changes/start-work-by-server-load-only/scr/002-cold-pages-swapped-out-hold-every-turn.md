# SCR-002: Cold pages swapped out hold turns on a host with free memory

Status: accepted

Recommended: a) hold a turn on swap growth only while memory pressure `some avg60` is at or over 5.

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-1922`
Iterations affected: 40 turn waits on 178 between 2026-12-26 and 2026-12-29
Cost to date on this criterion: 22.4 run-hours of waiting in four days, 9.1 of them on 2026-12-28, by the `turn_waiting` events of the loop database

## Current text

> SHALL start only while no page was swapped out over one second

## Why the loop cannot satisfy it

178 has its 8 GB of swap full and 17 to 19 GB available. On such a host the
kernel swaps out cold pages all day, 48 to 64 KB/s in two of three samples of
2026-12-29, while memory pressure `some avg60` stays at 1.26 and nothing
stalls. The text reads each such page as a shortage and holds the turn for up
to 2.5 hours.

## Fault layer

Spec

## Proposed replacement

a) "SHALL wait while a page was swapped out over one second and the memory
   pressure `some avg60` is at or over 5, or cannot be read", the bound at
   which `testing/FR-9330` counts the swap in use, with scenario S3.
b) Leave the text; turns wait while the swap of the host is full.

## Behavior change?

**YES**

A turn starts beside cold pages leaving memory. A host that pages still holds
turns by this rule, and one short of memory by `testing/FR-9330`.

## Blast radius

contained
Capabilities affected: coding-loop

## Downstream regeneration required

- [ ] contract.yaml: a row for `coding-loop/FR-1922/S3`
- [x] specs/coding-loop/spec.md
- [x] tasks.md (1.3)
- [x] test for `coding-loop/FR-1922/S3`

## Alternatives considered

A bound on pages per second: the figure would depend on the disk and the page
size, and 1416 pages in one second (5.5 MB) stalled nothing here.

## Decision

By: orchestrator (standing permission 12)
Date: 2026-12-29
Rationale: Option a). Swapping out cold pages is no shortage; memory pressure measures the time lost to one, and the same bound already decides whether the swap in use counts.
