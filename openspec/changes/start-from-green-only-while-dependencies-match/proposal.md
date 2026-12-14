## Why

On 2026-12-13 RESHER's loop logged "held by its dependency
174-speed-up-and-stabilize-tests, which has not landed" 162 times in 12
hours for 175-parallelize-synchronous-tests and
211-split-resher-long-pole-test-files, though 174 was archived on main on
2026-12-11. `origin/green` had last moved on 2026-12-07. A loop on main
starts from `origin/green` when its own change directory is the same there
(`coding-loop/FR-261`), so both loops started on a tree where 174 was still
open, the picker held every task (`verification/FR-9123`), the loop ended,
and the watch, which reads main where the dependency is met
(`verification/FR-1293`), started it again (the design's Evidence).

## What Changes

- `coding-loop/FR-261` compares, besides each change the loop runs, each
  change its `depends_on` names (by id, or by number as the id starting
  with it): when one differs between `origin/green` and the base, archived
  or ticked on the base since green, the loop starts from the base.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/git.ex`: `start_point/3` compares the dependencies' change directories.
- Tests: `packages/lagrange_loop/test/lagrange/loop/green_start_test.exs`, `packages/lagrange_loop/test/lagrange/loop/green_start_dependency_test.exs` (new).

The app touched is `lagrange_loop`.
