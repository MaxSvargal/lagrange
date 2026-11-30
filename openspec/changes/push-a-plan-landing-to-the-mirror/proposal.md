## Why

Under `loop: [push: true]` a code landing pushes the merged `main` to the
mirror (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:779`, `green?`
passed to `Land.queued` as `push:`, and `push/2` at
`packages/lagrange_loop/lib/lagrange/loop/runner.ex:885`). A plan landing
does not: `Lagrange.Loop.PlanRun` calls `Land.land` with no `push:`
(`packages/lagrange_loop/lib/lagrange/loop/plan_run.ex:192`), so the
approved plan is a merge on the loop clone's local `main` that the mirror
never receives until a later code landing of the same change carries it.

The loop's simulation (`simulate-the-loop-with-a-fake-agent`, scenario
`coding-loop/FR-307/S1`) found it on its first tick: the topology check
"no clone holds a local commit on main" of `testing/FR-1189` failed with
the plan's merge on the clone's `main` and the mirror's `main` one commit
behind. Until a code loop lands, every other clone, the person's and a
second host's, sees the change unplanned and may start a second plan run;
a clone redeployed from the mirror loses the plan.

## What Changes

- **A plan landing pushes as a code landing does** (`coding-loop/FR-933`):
  with `push: true` and a base of `main`, `PlanRun` lands with `push:
  true`, so `Land.land` follows the mirror, merges and pushes under the
  same lease; the `plan_landed` event records `pushed`. A refused push
  ends the run `waiting` with `plan_not_landed`, as a conflict does today.
- Without `push: true` nothing changes: the plan lands on the local base.

## Non-Goals

- Changing how a code landing pushes, or the lease.
- Pushing a plan kept as a draft by `plan_approval: :human` when its
  status stays approved (`keep/6`); only a landing pushes.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-933`.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/plan_run.ex` (`land/8`).
- New test `packages/lagrange_loop/test/lagrange/loop/plan_push_test.exs`.
- The app `lagrange_loop`; no resource changes.
