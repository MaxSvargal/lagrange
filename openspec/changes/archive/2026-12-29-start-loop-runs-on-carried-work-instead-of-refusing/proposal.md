## Why

On 2026-12-15 the RESHER loop on gate@178 refused to start its most-blocking engines with `refused_start
reasons=["<change> is carried already; land or tick it instead of starting it again: ..."]`, the check of
`coding-loop/FR-10011` (`mix lagrange.loop log` in `~/loops/resher`). Three shapes, none of which a person or the loop
clears by itself:

- `19-build-settlements-engine`: 13651b0a8650 on `main`, "19-build-settlements-engine 5.3: ... (partial)", trailer
  `Task: 5.3`, and 5.3 open in `tasks.md`. A partial commit is work in progress, so "tick it" never comes.
- `178-load-reference-data-from-official-sources`: 7d1f22cda85a and 7161be6c2203 on `main` carry the gates task 8.2,
  still to be confirmed. Same refusal.
- `18-add-stock-ledgers-and-moving-average`: hand-backs `lane/rs18d-1214` (23 h old) and `lane/rsland-1214` (12 h old)
  conflict with `main`, so `mix lagrange.ship` cannot land them, and nobody does. 56 dependent changes wait.

The owner's rule of 2026-12-15: nothing may stop an agent from starting work. The check is
`packages/lagrange_loop/lib/lagrange/loop/preflight.ex`; evidence: `design.md`, "Evidence".

## What Changes

- **`coding-loop/FR-10158`: a landed commit carrying an open task is a note, not a refusal.** The run starts; its
  prompt names each such commit and says to finish the task on top of it or tick it with its records.
- **`coding-loop/FR-10159`: a hand-back refuses only while it can land.** When every hand-back of a change conflicts
  with `main`, the run starts from the newest; the base merge before its first task brings `main` into it, and the
  conflict goes to the merge turn (`coding-loop/FR-470`) or to the returned landing's repair (`coding-loop/FR-641`).
- SCR-002 of `refuse-to-restart-work-a-landed-or-handed-back-branch-holds` narrows the text of `coding-loop/FR-10011`
  for the loop's run.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: coding-loop/FR-10158, coding-loop/FR-10159 (added).

## Non-Goals

- `mix gatehouse.lane.new --change`: an orchestrator's command; it keeps the refusal and its advice.
- A hand-back that merges cleanly: it still refuses, and `coding-loop/FR-10012` alerts the orchestrator to ship it.

## Metric

- Loop starts refused as carried on the RESHER loop: 3 changes on 2026-12-15 (19, 178, 18), holding 56 dependents;
  target 0 for these shapes.

## Impact

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/carried.ex`: `loop_start/2` sorts what carries a change into
  refusals, notes and the hand-back to continue.
- `packages/lagrange_loop/lib/lagrange/loop/preflight.ex`: refuses only on `loop_start/2`'s refusals.
- `packages/lagrange_loop/lib/lagrange/loop/runner.ex`: `carry/3` puts the notes and the hand-back into the run's
  options before the preflight.
- Tests: `carried_test.exs`, the new `carried_start_test.exs`.
