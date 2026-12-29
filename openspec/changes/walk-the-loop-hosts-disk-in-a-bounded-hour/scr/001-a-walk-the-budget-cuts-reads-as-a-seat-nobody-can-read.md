# SCR-001: a walk the budget cuts reads as a seat nobody can read

Status: accepted

Recommended: extend `deployment/FR-9393` with scenario S6 (`person/001-a-cut-walk-keeps-what-it-read.patch`).

## Trigger

Signature: repeat-gap
Criterion: deployment/FR-9393
Iterations affected: `lagrange-health-disk.service` on 178, 2026-12-29: `lagrange-8` and `lagrange-16` at 07:17, other seats each hour
Cost to date on this criterion: $0.00

## Current text

> The disk pass SHALL measure the seat whose last line is oldest first, SHALL stop measuring when `LAGRANGE_WALK_SECONDS` (300) has passed or `LAGRANGE_WALK_HOUR_SECONDS` (540) less what the hour's earlier passes spent (`DIR/.walk-budget-disk`) is used, and SHALL print and keep the last line of each seat it did not measure. Its first measured tree SHALL be allowed to run to 600 s or the budget left.

## Why the loop cannot satisfy it

The text says what a seat shows that the pass did not start on, not one it started on and could not finish. The pass at 07:17 had spent 539 of its 540 s. `du` over `lagrange-8` alone took 88 s, so its timeout killed it before the total, and the line read `du gave no total`. Vanishing files are not the cause: `du` gave a total in each of 945 runs over a tree that changed under it.

## Fault layer

Spec. The deadline has no rule for the seat it falls in.

## Proposed replacement

> The text and scenario S6 in `person/001-a-cut-walk-keeps-what-it-read.patch`.

## Behavior change?

**YES**

A cut seat shows its last line, or the sum of what was read, and goes first in the next pass. The alert stays for a seat of which nothing was read.

## Blast radius

contained
Capabilities affected: deployment

## Downstream regeneration required

- [x] contract.yaml (the same patch)
- [x] specs/deployment/spec.md (the same patch)
- [x] tasks.md (1.2)
- [ ] tests for deployment/FR-9393/S6: it exists and holds the key `deployment/FR-9393` until the patch is applied; then retag it

## Alternatives considered

A larger hour's budget. Rejected: some seat still stands at the deadline, and the walk takes the disk from the runs.

## Decision

By: orchestrator
Date: 2026-12-29
Rationale: A larger budget only moves the cut; the last line of a cut seat keeps the alert honest.
