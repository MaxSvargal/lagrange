## Context

The loop grades every rebased branch before the base moves, so a red
base means one of three things: a flaky step, an interaction no single
run saw, or a commit that did not come through the loop. Only the second
is the loop's to undo.

## Decisions

- **Rerun before blaming.** A step that fails once and passes on rerun
  is a flake; `gatehouse.quarantine` already owns that, and a revert
  would remove a good change.
- **Bisect over the loop's own record.** The loop records each base
  commit its gate passed on (preflight and finish). Bisecting from the
  last green commit over first-parent commits, running only the failing
  steps, finds the first red commit in a logarithmic number of runs.
- **Revert only what the loop merged.** A loop merge returns the base to
  a state a person approved when reverted, and the change stays approved,
  so the revert needs no new approval. A person's commit is a person's
  call: the loop asks, naming the commit and the findings.
- **The reverted change comes back with its evidence.** Reverting the
  archive commit restores the change folder as approved; the failing
  findings become its repair, so the next run starts where the base
  broke. Two reverts of one change mean the gate cannot tell it apart
  from its neighbours; a person decides.
- **Cost is measured per stream, in converged tasks.** Tokens per task
  vary by task, so the breaker reads a median over a window, and the
  share of parked tasks catches a stream that converges cheaply because
  it parks everything hard.

## Reuse record

- The merge lock, the finish and the repair run (`coding-loop/FR-020`).
- The red-base refusal (`coding-loop/FR-021`) and per-turn usage
  (`coding-loop/FR-022`).
- `gatehouse.quarantine` for a flaky step; the rule breakers
  (`coding-loop/FR-029`) pause a rule whose merge was reverted.

## Risks / Trade-offs

- **A revert lands with no person awake.** It only ever returns the base
  to a commit the gate passed, and it is a run event and a digest line.
- **Bisect costs gate runs.** It runs only the failing steps, and it runs
  under the merge lock, so no finish races it.

## Enforcement

The bisect and the revert are runner code tested per scenario; the
revert is graded by the same gate before the base moves.

## Open Questions

None.
