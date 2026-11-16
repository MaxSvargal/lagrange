## Why

On 2026-11-11 every commit touching `packages/lagrange_loop/lib` made the
`rehearsal.txt` of 5 to 6 unrelated open changes stale, because a
rehearsal records the tree hash of that directory. The orchestrator re-ran
`mix lagrange.loop rehearse` for each of them before every task commit, 3
times in one lane. Each run is one real agent turn, so the cost is tokens
and minutes spent on changes the commit does not touch.

`rehearse-a-loop-change-at-its-finish` rehearses only the change being
finished and does not decide which changes `precommit` judges, so it does
not cover this.

Metric: manual `mix lagrange.loop rehearse` runs per landed lane, counted
from the friction ledger and the session transcripts. Today it is 3 or
more for a lane that touches the loop's lib; the change worked when it is
0 outside the lane's own change, with `mix lagrange.land` doing the rest.

## What Changes

- In `precommit`, the `loop.rehearsal` step (`coding-loop/FR-246`, in
  `ops/lib/gates.ex` and `Ops.LoopRehearsal`) judges only the changes whose
  directory the diff touches or that a `Change:` trailer names.
- `prepush` and `mix lagrange.land` still judge the whole set.
- When `mix lagrange.land` finds stale rehearsals it rehearses them as the
  orchestrator actor on the land tree and commits them there.
- No new gate step: an existing step's scope narrows.

## Non-Goals

- Changing what a rehearsal records or what makes it stale.
- Rehearsing in a lane that has no loop change.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-246` narrows the step at `precommit`,
  keeps the whole set at `prepush` and `land`, and gains `S5` to `S7`.

## Impact

- `ops/lib/gates.ex`, `ops/lib/loop_rehearsal.ex`, and `mix lagrange.land`
  in `packages/lagrange_loop`.
- Apps: ops, lagrange_loop.
