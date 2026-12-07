## Why

On 2026-12-07 the 217 host fell to 4.8 GiB free, under the 8 GiB floor
prepush needs, and every proof there would have failed. 65 GB of the 68 GB
under `_loop/worktrees` were the lanes of 28 queued Lagrange hand-offs: the
runner copies its slot's `deps/` and every package's `_build` into a lane
when it hands the change off (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1276`),
and on ext4 `cp --reflink=auto` makes a full copy, about 4 GB a lane, kept
for the hours the lane waits (`## Evidence` in the design).

## What Changes

- A hand-off lane is checked out with no build: no copy of the slot's
  `deps/` or `_build`.
- The lander, before a lane's gates, clones the repository checkout's
  `deps/` and `_build` into a lane that has no `deps/`, so only the lane
  being landed holds a build.

## Impact

`Lagrange.Loop.Runner` hand-off, `Gatehouse.OpenSpec.Land`. No setting,
no data. A landing compiles what its diff changes against the base's build
instead of against the run's.
