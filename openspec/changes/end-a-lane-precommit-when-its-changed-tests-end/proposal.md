## Why

A whole-suite lane precommit of a product does not finish on the check host under load. In RESHER lane rs11h-1127 the runs
gate6, gate7 and gate8 ended with exit 124 ("seat N of resher ran over its wall time of 3600 s; stopped") at 178 load 60 to
190, with admission waits "below the floor of 16" and 0 FAILED lines; every static step was green and the test the lane
changed had passed inside gate8 (`~/lanes/rs11h-1127.md:4`, `:44-46`). Any edit under `lib/resher_web` selects 501 of 501 test
files through the router closure (`~/lanes/rs11h-1127.md:7`), so a lane that touches one view waits for the whole suite on a
host the train also uses. The lane gate runs `mix precommit` as one command to the seat wall
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1096`), and its verdict exists only when every
test lane has ended.

The open draft `land-on-affected-tests-and-prove-main-after` (branch `lane/affgate-1127`, `testing/FR-1583`) narrows the
train's landing gate to the affected tests. It does not touch the lane's precommit, which is where a product with a wide
closure spends the hour.

## What Changes

- **`testing/FR-1591`: a lane precommit reports its verdict once the test lanes that hold the lane's changed tests end.** The
  changed tests are the test files the diff adds or edits plus the tests of the changed source files by direct reference (not
  through the router or other wide closures). When those test lanes are green and every static step is green, the gate
  ends green with the line `lane verdict: changed tests green, N of M selected test files not run here, left to the train`.
  A red in a changed test lane ends the run red at once. The remaining test lanes are stopped, not waited for.
- The train's prepush (or the landing gate of the draft above) proves the rest. The verdict record carries the share of the
  selection that ran, so a landing never counts a narrowed precommit as a whole proof.
- The setting is `gates: [precommit_scope: :changed | :selected]`, `:selected` (today's behaviour) when unset.

## Non-Goals

- The selection closure itself (see `select-only-the-tests-that-use-a-config-data-file-or-support-module`).
- The landing gate of `land-on-affected-tests-and-prove-main-after`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1591` (added).

## Metric

- RESHER lane gates ended by the seat wall: 3 of 3 whole-suite runs of lane rs11h-1127 under load. Target 0 for a lane whose changed tests are green.

## Impact

- `packages/gatehouse/lib/gatehouse/tests/lanes.ex` (lane pool and verdict), `packages/gatehouse/lib/gatehouse/tests/affected.ex` (the direct selection), the verdict record, and the `gates` settings row.
