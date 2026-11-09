## Context

A loop that runs unattended can spend a subscription window on a stream
whose tasks keep repairing or parking. The breaker reads the per-turn
usage the loop already records.

## Decisions

- **Cost is measured per stream, in converged tasks.** Tokens per task
  vary by task, so the breaker reads a median over a window, and the
  share of parked tasks catches a stream that converges cheaply because
  it parks everything hard. A product sets `cost_ceiling` from its own
  numbers; no default would fit.

## Reuse record

- Per-turn usage (`coding-loop/FR-022`); holds (`coding-loop/FR-011`).

## Risks / Trade-offs

- **A held stream waits for a person.** That is the point: the numbers
  say the work will end in an ask anyway.

## Enforcement

The breaker is runner code tested per scenario.

## Deferred

By the owner's simplification review (2026-11-05):

- **Cut: reverting the change that turned the base red** (was
  `coding-loop/FR-030`, the base check on each head, the rerun, the
  bisect over recorded heads and the runner's revert). A finish lands one
  rebased, re-graded branch at a time (`coding-loop/FR-032`), so a red
  base after a finish needs a flake or an interaction no run saw; `git
  bisect run` over the recorded heads finds that by hand if it ever
  happens. Build it only after a red base from a loop finish is seen
  more than once.
  A revert because a person rejected a landed result is a different
  trigger and is not cut: it lives in `coding-loop/FR-044`
  (`review-and-land-a-finished-change`), which reverts the change's
  merge commit with `git revert -m 1`. When the red-base revert is
  built, it reuses that revert and its landing.
- **Deferred: the stream breaker** (`coding-loop/FR-031`, this draft). No
  loop runs unattended on the base yet, and `drive-a-loop-from-a-chat-within-limits`
  defers the `--stream` pause target this breaker lifts with. Build it
  when a product runs the loop overnight and its `report` shows a stream
  past a ceiling it would set; restore `resume --stream` with it.

## Open Questions

None.
