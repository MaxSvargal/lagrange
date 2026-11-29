## Why

The operator (2026-11-28) moves new work onto the coding loops on the CI
host loop@217.194.148.240 and wants them to run stably there. The loop
host runs `watch: false`, so every change starts with
`mix lagrange.loop run CHANGE`. Only the watch moves a checkout's base
(`packages/lagrange_loop/lib/lagrange/loop/watch.ex:81` through `Lagrange.Loop.Pin.advance/4`); `run` does
not:

- `Lagrange.Loop.Runner.run/3` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:100`) calls `Git.start_point/3` on the local base
  branch as it is. On 217 the local `main` of `~/loops/lagrange` sat at
  573569371, 1389 commits behind `origin/main`, so a change that exists
  only on `origin/main` matched `origin/green` (absent on both), the run
  started from `origin/green` and refused: "Unknown item
  'pass-the-host-tiers-on-the-loop-host'".
- After the orchestrator moved the checkout by hand, `mix lagrange.loop`
  stopped on "lock mismatch" for ex_sandbox, spark, reactor and ash until
  a manual `mix deps.get`.

## What Changes

- `run` fetches its base and fast-forwards a local base branch that is
  behind its upstream before it picks the start point, as the watch does.
- When the new commit's `mix.lock` differs from the checkout's, `run`
  runs `mix deps.get` and then re-executes itself on the new dependencies,
  printing one line that says so; a failed `deps.get` moves the checkout
  back and refuses with the output's last lines.
- A local base that diverged from its upstream is kept and the run says
  which commits differ, as the watch's `coding-loop/FR-318` does.

## Impact

`packages/lagrange_loop/lib/lagrange/loop/runner.ex`,
`packages/lagrange_loop/lib/lagrange/loop/git.ex`,
`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex` and their tests.
