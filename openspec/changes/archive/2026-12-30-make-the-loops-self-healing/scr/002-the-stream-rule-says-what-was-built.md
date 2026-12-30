# SCR-002: the delta of FR-031 holds rules of a change that is not built

Status: accepted

Recommended: accept; the living spec then says what the loop does.

## Trigger

Signature: archive refused
Criterion: `coding-loop/FR-031`, `coding-loop/FR-1944`
Iterations affected: 0
Cost to date on this criterion: $0.00

## Current text

The MODIFIED `coding-loop/FR-031` was written over the delta of
`probe-a-held-stream-and-skip-host-faults`, "which archive first" (SCR-001).
It names the probe of `coding-loop/FR-498`, the holds `breaker:<change>` and
the scenarios `S4` to `S6`. The MODIFIED `coding-loop/FR-1944` gives its two
scenarios new titles.

## Why the loop cannot satisfy it

`probe-a-held-stream-and-skip-host-faults` has none of its 6 tasks done, and
none of `FR-442`, `FR-498` to `FR-500` is a living requirement. Archived as
it stands, the living spec would promise a probe that no code runs.
`Lagrange.Loop.StreamCost` still lifts a hold only by `resume --stream`.
For `FR-1944`, a MODIFIED block may not drop the titles of living scenarios.

## Fault layer

Spec

## Proposed replacement

- `coding-loop/FR-031`: the living text with one change, the parked share
  opens the fix item `stream:park:<name>` and places no hold. `S4` to `S6`
  stay with `probe-a-held-stream-and-skip-host-faults`.
- `coding-loop/FR-1944`: the old title under REMOVED, the same id with its
  new title and scenarios under ADDED.
- `depends_on` no longer names `probe-a-held-stream-and-skip-host-faults`.

## Behavior change?

**NO**. The text now matches the code and its tests.

## Blast radius

isolated. Capabilities affected: coding-loop.

## Downstream regeneration required

- [x] specs/coding-loop/spec.md and .openspec.yaml
- [x] contract.yaml, tasks.md and tests: none

## Decision

By: orchestrator (standing permissions item 1, no behaviour change)
Date: 2026-12-30
Rationale: The operator asked for this archive in chat on 2026-12-30: "Yes, do all three and merge to main". A spec that names unbuilt rules misleads the next session.
