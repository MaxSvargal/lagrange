## Why

On 2026-12-30 the steward refused all four finished lanes of RESHER it tried to land, each with "could not compile dependency :phoenix_live_dashboard". The code was green. Seat 1 of RESHER on the staging host held a build with 25 links into a deps cache of an older `mix.lock`, and the disk keeper had removed that cache.

Mix links a dep's `priv`, `include` and `src` into the build once, when it compiles the dep. A later run with other deps leaves an unchanged dep alone, so its link still leads to the old cache. Two more seats held 28 such links each to a cache that still stood. The seat script did not look at those links; the step now stands at `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:2965`.

## What Changes

- **`deployment/FR-12276`**: before a run, a lane-gate seat links its build to its own deps where a link leads to deps outside the seat, and says how many it moved.

## Non-Goals

- The cache of deps by `mix.lock` and how the disk keeper cleans it: a cache nothing uses stays free to go.
- Links to a package of the repository: they lead inside the seat's tree already.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: ADDED `deployment/FR-12276`.

## Impact

- `lagrange_host`, `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`: one step before the run.

## Consumers

- Every product whose checks run on a lane-gate seat.
  Cost: a walk over the links of the build, under a second.
  Escape hatch: none is needed; a seat whose links are right is left as it is.

## Metric

| Item | Baseline (MEASURED 2026-12-30) | Target |
|---|---|---|
| Finished lanes refused in a day for a dead link of a seat | 4 | 0 |
