## 1. Start from green only while the dependencies match (`coding-loop/FR-261`)

- [ ] 1.1 Keep `coding-loop/FR-261/S1` and `S2` green in `packages/lagrange_loop/test/lagrange/loop/green_start_test.exs`, and write `coding-loop/FR-261/S3` in `packages/lagrange_loop/test/lagrange/loop/green_start_dependency_test.exs` as a table of a dependency open, archived by its full name, archived by number and dangling, against the start point and the held reason; then let `Lagrange.Loop.Git.start_point/3` compare the dependencies' change directories too. {tokens: 15000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/git.ex -- only the change's own directory compared.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/green_start_dependency_test.exs -- the archived rows start from `origin/green` and hold 1.1.
  Verify: `lagrange-lane-run lagrange files: packages/lagrange_loop/test/lagrange/loop/green_start_test.exs,packages/lagrange_loop/test/lagrange/loop/green_start_dependency_test.exs,packages/lagrange_loop/test/lagrange/loop/held_task_start_test.exs --wait 3000` green.
