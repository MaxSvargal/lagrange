## 1. Move without changing

- [ ] 1.1 {tier: mechanical} {tokens: 4000} {no-behavior: a recorded baseline} Record the baseline: run `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test` and keep the counts of tests, failures and skips, and re-measure the table in design.md `## Evidence` on the starting tree. Verify: the counts and lines are written in this task's commit message.
- [ ] 1.2 {tier: mechanical} {tokens: 40000} Move the landing functions into `Lagrange.Loop.Runner.Landing` (`packages/lagrange_loop/lib/lagrange/loop/runner/landing.ex`) and the base-merge functions into `Lagrange.Loop.Runner.BaseMerge` (`packages/lagrange_loop/lib/lagrange/loop/runner/base_merge.ex`), by design D1 and D2. Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test`: the same counts as 1.1.
  Fault-injection plan: let `Landing.push/2` push when `push_mode` is off; `runner_land_push_test.exs` fails. Second: let `BaseMerge` skip the standing merge rule; `standing_merge_test.exs` fails.
  Oracle: `git diff --stat main -- packages/lagrange_loop/test` prints nothing, and `mix xref graph --source lib/lagrange/loop/runner/landing.ex --sink lib/lagrange/loop/runner.ex` finds no path, nor does it from `base_merge.ex`.
- [ ] 1.3 {tier: standard} {tokens: 25000} Add seam tests `packages/lagrange_loop/test/lagrange/loop/runner/landing_test.exs` and `packages/lagrange_loop/test/lagrange/loop/runner/base_merge_test.exs`, each driving its module with a `Runner.State` struct and a git fixture root, with no loop run.
  Fault-injection plan: make `Landing.land/3` enqueue twice; `landing_test.exs` fails on the queue length. Second: make `BaseMerge` merge an unreserved base; `base_merge_test.exs` fails.
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/runner` green.
- [ ] 1.4 {tier: mechanical} {tokens: 3000} {no-behavior: a measurement} Measure `wc -l` of `runner.ex` and the two new files, written in design.md `## Evidence`. Verify: `runner.ex` lost the lines the table names.

## 2. Gates

- [ ] 2.1 {tier: gate} {tokens: 6000} {no-behavior: gate runs} Run `mix gatehouse.openspec.task_commit move-the-runners-landing-into-its-own-module --ticked` and `mix openspec.check`. Verify both green.
