## Why

On 2026-11-19 a RESHER lane landed backend actions whose screens come in
later tasks, and the reachability gate found 90 new debt rows only at the
train, after the lane had handed back green. The lane had to be reopened
to write rows it could have written while it held the context. Observed by
the orchestrator, not a timed measurement.

RESHER's gate runs in `mix prepush`, with its debt ratchet at
`resher@38fe0746bf89:tools/gates/ui_reachability.ex:744`; the Lagrange port drafted in
`prove-each-action-reachable-by-a-person` (on branch
`lane/ui-reachability-draft`, commit `84fa49b0e`, not on main) keeps that
placement as a Non-Goal: "Running the gate in mix precommit", because the
whole walk over the compiled call graph is too slow for each commit. So
reachability debt is found a lane later than every other finding.

## What Changes

- **An incremental reachability check at the commit gate
  (`verification/FR-1365`).** At `mix precommit` and the hand-back, the
  check walks only from the entry points and to the actions in modules the
  diff against the base touches, and checks only the rows the diff adds or
  edits. It reports the same findings as the full walk for those targets:
  an unreachable action or route, a malformed or unneeded row, a new debt
  row. Its budget is 60 seconds; past it the step reports `skipped:
  budget` and the full walk in `mix prepush` still runs. The full walk
  stays in `mix prepush` and the landing run.

## Non-Goals

- Changing the rules, row kinds or the debt ratchet of the reachability
  gate.
- Removing the full walk from `mix prepush`.
- A reachability gate for products that have none; the generic gate is
  the draft named above.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-1365` (added).

## Metric

- Reachability findings first seen at the train rather than in the lane
  that made them: 90 rows in one RESHER lane on 2026-11-19 (observed; task
  2.1 records the figure as `MEASURED <date>`). Target 0.
- Wall time of the incremental check at the commit gate: target p90 under
  60 seconds on the loop host.

## Impact

- `gatehouse`: the reachability gate gets an incremental mode and a commit
  gate step. Where the gate lives depends on Open Questions in the design:
  RESHER's `tools/gates/ui_reachability.ex` today, the generic gate once
  `prove-each-action-reachable-by-a-person` is approved.
