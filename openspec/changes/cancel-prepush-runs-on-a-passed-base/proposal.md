> Superseded 2026-11-16 by `keep-a-run-whose-base-moved`: cancelling a run on a passed base threw away 19 of the last 40 prepush runs on dev1; that change keeps the run and lands it by an incremental re-proof. `deployment/FR-402` is not built; `deployment/FR-403` is covered by `mix gatehouse.heavy cancel` of `run-one-prepush-per-branch-and-reattach-its-wait` (its design D6). Kept as a draft for its record; not to be approved.

## Why

On 2026-11-15 three prepush runs (6d2db1c4, df131013, 48c0b82a) ran on a
base that main had already passed. A green verdict on such a run could not
fast-forward land. Each held one of the 2 seats on dev1 for 40 to 60
minutes, and each was ended by hand with `lagrange-prepush --cancel`. A
second gap showed in the same cleanup: `--cancel` of a queued sha that has
no unit yet refuses with "is not running", so a queued stale run had to
wait for its turn before it could be ended.

The refusal is exercised at `packages/lagrange_host/test/loop_host_prepush_test.exs:162`, and its die is in `lagrange-prepush` at line 141.

## What Changes

- **A stale base ends a run.** When main moves, every running prepush run
  of a branch other than `main` whose commit does not contain the new main
  is cancelled with a verdict row `stale base` and exit 130, naming the
  main sha it fell behind (`deployment/FR-402`). A queued run is cancelled
  so only when its merge with the new main conflicts; one that merges
  cleanly stays queued, since its unit merges the new main when it starts
  (`refresh-a-queued-prepush-on-a-moved-main`, `deployment/FR-416`). A run
  of `main` is never cancelled this way. The heavy queue of
  `queue-heavy-runs-and-wait-on-them-by-id` drops such an entry before it
  is admitted.
- **The land tool builds on current main.** Batches are built only on the
  current main; a lane whose base is stale is rebased or merged first, not
  queued (`coding-loop` land tool of `land-a-batch-in-one-command`).
- **`--cancel` of a queued sha.** `lagrange-prepush --cancel SHORTSHA` for
  a sha that is queued and has no unit records exit 130 and removes the
  queue entry, instead of refusing (`deployment/FR-403`).

## Non-Goals

- Cancelling a run whose commit contains the new main, or any run of
  `main`.
- Superseding a newer sha of the same branch (`deployment/FR-386`).
- Choosing when main moves.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-402` and `deployment/FR-403` (added).

## Metric

- Seat minutes spent on runs that could not land: about 120 to 180 on
  2026-11-15 (3 runs of 40 to 60 minutes); target 0 per week, falsified by
  one verdict row of a run that ended with a commit lacking the main it
  started beside, after that main passed (`deployment/FR-402/S1`).

## Impact

- lagrange_host: `priv/ansible/roles/loop_host/files/lagrange-prepush`
  (`--cancel`, the main-moved hook) and the heavy queue it calls.
- Depends on `queue-heavy-runs-and-wait-on-them-by-id` (queue ids and
  `superseded` state) and touches the batch builder of
  `land-a-batch-in-one-command`.
