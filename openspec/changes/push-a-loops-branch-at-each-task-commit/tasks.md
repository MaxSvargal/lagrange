## 1. Push the branch

- [ ] 1.1 Write `coding-loop/FR-1988/S1` and `S3` first in `packages/lagrange_loop/test/lagrange/loop/task_commit_push_test.exs` with `run_loop/4` of `Lagrange.Loop.Case` over a fixture repository whose `origin` is a bare repository in the test's tmp dir, as `land_mirror_push_test.exs` builds it; S1 is red today. Then add `push_branch/4` by design D1 and call it at the three callers of `commit_or_park/5` in `packages/lagrange_loop/lib/lagrange/loop/runner.ex`. Verify the file and `land_mirror_push_test.exs` pass. {tokens: 35000} {tier: standard}
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- drop the `push: true` guard: S3 fails because the branch is on `origin`
  Oracle: pushing at the landing only passes S3 and fails S1.
- [ ] 1.2 Write `coding-loop/FR-1988/S2` first in the same file with an `origin` whose `pre-receive` hook refuses once; red after 1.1 if the run parks. Then record `branch_push_failed` and keep the last pushed sha by design D2, and name an unpushed head in `Lagrange.Loop.Status`. Verify the file passes. {after: 1.1} {tokens: 25000}
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- return a park on a failed push: S2 fails because the run is waiting
  Oracle: a lease on the commit just made instead of the last pushed sha passes S1 and fails S2's second push.

## 2. Gates

- [ ] 2.1 Run the lane gate and `mix openspec.check`. Verify each exits 0. {after: 1.2} {no-behavior: gate runs} {tokens: 4000} {tier: standard}
