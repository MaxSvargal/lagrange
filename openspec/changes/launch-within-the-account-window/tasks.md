## 1. The window reader and the launch gate (`coding-loop/FR-1876`, `coding-loop/FR-1877`)

- [x] 1.1 Write `coding-loop/FR-1876/S1`, `S2` and `coding-loop/FR-1877/S1` first in `packages/lagrange_loop/test/lagrange/loop/launch_window_test.exs` over fixture use rows and usage records; red on the base, which has no `Lagrange.Loop.LaunchWindow`. Then `launch_window.ex` (design D1 to D4) and its call in the turn and lane launch paths, and the window per account in `limits`.
  Verify: `cd packages/lagrange_loop && nice -n 10 env ELIXIR_ERL_OPTIONS="+S 2" mix test test/lagrange/loop/launch_window_test.exs --max-cases 2`, on 178 through `precommit`. Ran in the worktree with MIX_DEPS_PATH=../../deps: red on the base (module undefined, 0/6), then 5 passed after the code; 178 through precommit is the orchestrator's.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/launch_window.ex -- `fits?/3` always true
  Caught-by: packages/lagrange_loop/test/lagrange/loop/launch_window_test.exs -- "a launch past the window waits for the reset"
  Result: with `fits?/3` always true the run failed 3 of 5 (this test, "turns of the window are a lower bound" and the sonnet test); reverted, 5 passed.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/launch_window.ex -- an unreadable window defers
  Caught-by: packages/lagrange_loop/test/lagrange/loop/launch_window_test.exs -- "an unreadable window launches as before"
  Result: with the unreadable window deferring the run failed 3 of 5 (this test among them); reverted, 5 passed.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/launch_window.ex -- the model pick takes sonnet for every task
  Caught-by: packages/lagrange_loop/test/lagrange/loop/launch_window_test.exs -- "a short window moves a mechanical task to sonnet"
  Result: with sonnet taken for every task the run failed 3 of 5 (this test among them); reverted, 5 passed.

## 2. The once-per-window alert (`coding-loop/FR-1878`)

- [x] 2.1 Write `coding-loop/FR-1878/S1` first in the same test file; red on the base, where `health_pass.ex` has no `launch:deferred:` finding. Then the finding (design D5).
  Verify: the same command as 1.1, on 178. Ran in the worktree: the alert test red before the finding (5 of 6 passed), 6 passed after; 178 is the orchestrator's.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass.ex -- the key omits the reset, or each deferral opens an item
  Caught-by: packages/lagrange_loop/test/lagrange/loop/launch_window_test.exs -- "three deferrals in a window are one alert"
  Result: with one item per deferral (key without the reset, count 1) the run failed 1 of 6 (this test); reverted, 6 passed.

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000}
