## Why

Two rules decide whether a new loop turn may start, and on a shared host
they disagree.

- The approved change `admit-coders-and-agents-by-measured-load`
  (`coding-loop/FR-618`, 0 of 6 tasks) holds every new turn while the
  seat's five-minute load is at the seat's ceiling, "whatever the bound of
  `coding-loop/FR-412` says"
  (`openspec/changes/admit-coders-and-agents-by-measured-load/specs/loop-resources/spec.md:3`,
  `openspec/changes/admit-coders-and-agents-by-measured-load/specs/loop-resources/spec.md:9`).
  It reads the whole machine through `Gatehouse.HeavyRun.Seat.over/2`
  (`packages/gatehouse/lib/gatehouse/heavy_run/seat.ex:157`).
- The draft `admit-loop-turns-by-the-loops-own-load` (`coding-loop/FR-859`,
  queued for the owner's approval in the train entry of lane
  `t33xfix-1125`) scales the bound of `coding-loop/FR-412`
  (`openspec/specs/loop-resources/spec.md:283`) by the share of busy CPU
  time the loop's own units used, so that other accounts' gates and tests
  on the host stop holding the loop's turns. It names `coding-loop/FR-618`
  as a non-goal that "keeps its own figure".
- The bound today is one comparison in
  `packages/lagrange_loop/lib/lagrange/loop/load_admission.ex:41` and
  `packages/lagrange_loop/lib/lagrange/loop/load_admission.ex:42`.

Once both are built, the second hold undoes the first: on 130.17.17.61 the
five-minute load read 51.05 on 16 cores at 2026-11-25T16:02Z, over any
ceiling the host role sets, and almost none of it was the loop's. Every new
turn would wait on `coding-loop/FR-618` while `coding-loop/FR-859` admits
it.

## What Changes

- **One figure for a new loop turn (`coding-loop/FR-924`).** The ceiling
  hold of `coding-loop/FR-618` compares the same figure the bound of
  `coding-loop/FR-412` compares: the five-minute load net of steal
  (`coding-loop/FR-523`) times the loop's own share when that share reads
  (`coding-loop/FR-859`), the machine load when it does not. The hold
  line names both figures. The orchestrator's local spawns
  (`coding-loop/FR-619`) keep the whole seat's load: they are not loop
  units.
- After approval, an `scr/` file on `admit-coders-and-agents-by-measured-load`
  records that its "whatever the bound says" reads the one figure.

## Owner question

Two approved or owner-queued rules hold a new turn on different figures.

- (a) Recommended: one figure, as above. The ceiling stays a second bound,
  but only the loop's own load can reach it.
- (b) `coding-loop/FR-618` holds only the orchestrator's spawns
  (`coding-loop/FR-619`); loop turns read the bound of `coding-loop/FR-412`
  alone.
- (c) Keep both as approved: a loaded shared host holds every loop turn
  whatever the loop's own share.

## Non-Goals

- The bound, `load_per_core`, the ceiling or their halving
  (`coding-loop/FR-413`, `coding-loop/FR-605`).
- The end of a long load wait (`bound-a-turns-load-wait-and-flag-a-silent-run`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `loop-resources`: `coding-loop/FR-924` added.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/load_admission.ex`, and the
  ceiling hold `coding-loop/FR-618` adds there.
