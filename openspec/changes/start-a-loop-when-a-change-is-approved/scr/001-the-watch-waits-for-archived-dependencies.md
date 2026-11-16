# SCR-001: `coding-loop/FR-015` and `coding-loop/FR-016` start a change only once its dependencies are archived, and order starts without the waiting work

Status: accepted

Recommended: accept the proposed text: the watch starts a change once its dependencies are met by `verification/FR-1293`, and orders starts by `coding-loop/FR-492`; behaviour YES.

Covers: openspec/changes/start-a-loop-when-a-change-is-approved/specs/coding-loop/spec.md#coding-loop/FR-015
Covers: openspec/changes/start-a-loop-when-a-change-is-approved/specs/coding-loop/spec.md#coding-loop/FR-016

## Trigger

Signature: contradiction
Criterion: `coding-loop/FR-015`, `coding-loop/FR-016`
Iterations affected: 0 (found while implementing `wait-less-on-dependency-chains`, task 1.1)
Cost to date on this criterion: $0.00

## Current text

> `mix lagrange.loop watch` SHALL ... start one loop for each change whose metadata on the base reads approved, ... whose every `depends_on` is archived on the base, and that has no live or finished loop.

> Among startable changes it SHALL start them in order of `priority:`, lowest first and unset last, then of change id.

## Why the loop cannot satisfy it

`wait-less-on-dependency-chains` (approved) adds `verification/FR-1293`: a
dependency is met when it is archived, when every task of it is ticked, or
when every requirement and module the dependent cites from it has landed.
`Gatehouse.OpenSpec.Roadmap` now reads that rule for waves, state and the
startable set. `coding-loop/FR-015` still says "archived", so the watch would
hold a change the roadmap calls startable, and the two readings of one base
disagree. The same change adds `coding-loop/FR-492`, which orders starts by
priority (own or inherited from a waiting change), then by the number of open
changes waiting on each, then by id; `coding-loop/FR-016` orders by own
`priority:` then id. Both cannot hold for the same pair of startable changes.

## Fault layer

Spec

The requirements were written before the met rule existed; the code can
follow only one of the two readings.

## Proposed replacement

> `coding-loop/FR-015`: in the first paragraph, replace "whose every `depends_on` is archived on the base" with "whose every `depends_on` is met on the base (`verification/FR-1293`)", and the title's "once its dependencies are archived" with "once its dependencies are met". Scenario S1 stays as written: an archived dependency is met.

> `coding-loop/FR-016`: replace "Among startable changes it SHALL start them in order of `priority:`, lowest first and unset last, then of change id." with "Among startable changes it SHALL start them in the order of `coding-loop/FR-492`: priority as that requirement reads it, lowest first and unset last, then the number of changes waiting on each, most first, then change id."

## Behavior change?

**YES**

The watch starts a change whose dependency has every task ticked, or whose
cited requirements have landed, before that dependency is archived, and
among startable changes with equal priority it starts first the one that more
open changes wait on.

## Blast radius

coupled
Capabilities affected: coding-loop, verification

## Downstream regeneration required

- [x] contract.yaml (no change: the scenarios stay)
- [x] specs/coding-loop/spec.md
- [x] tasks.md (no change: the new behaviour is built by wait-less-on-dependency-chains)
- [x] tests for `coding-loop/FR-015/S1`, `coding-loop/FR-016/S1` (the new order is guarded by `coding-loop/FR-492/S1` to `S4` in `wait-less-on-dependency-chains`)

## Alternatives considered

Keep "archived" in the watch and use the met rule only in the roadmap. Rejected:
the roadmap and `status` would call a change startable that the watch never
starts, and the waiting share `verification/FR-1295` measures would not fall
where work actually runs.

## Decision

By: orchestrator, under the owner's standing permission 13
Date: 2026-11-16
Rationale: wait-less-on-dependency-chains is approved and its met rule and priority order hold for the whole loop; one reading of the base for the roadmap and the watch.
