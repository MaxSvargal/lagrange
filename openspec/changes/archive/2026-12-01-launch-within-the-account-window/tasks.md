## 1. The window reader and the launch gate (`coding-loop/FR-1876`, `coding-loop/FR-1877`)

- [x] 1.1 Write `coding-loop/FR-1876/S1`, `S2` and `coding-loop/FR-1877/S1` first in `packages/lagrange_loop/test/lagrange/loop/launch_window_test.exs` over fixture use rows and usage records; red on the base, which has no `Lagrange.Loop.LaunchWindow`. Then `launch_window.ex` (design D1 to D4) and its call in the turn and lane launch paths, and the window per account in `limits`.
  Verify: `cd packages/lagrange_loop && nice -n 10 env ELIXIR_ERL_OPTIONS="+S 2" mix test test/lagrange/loop/launch_window_test.exs --max-cases 2`, on 178 through `precommit`. Ran in the worktree with MIX_DEPS_PATH=../../deps: after review the file holds 10 tests (unit, readers, two runner-level tests over a scripted agent), 10 passed; also accounts_test, health_pass_test, subscription_limit_test, state_reporter_test, sessions_test, reviewer_turn_test: 77 of 79 passed, the 2 failures (accounts_test.exs:361 and :548, shell-CLI fixtures reading the host's sign-in and sudo) do not touch a launch (no `:launch`) and were not re-run on the base; 178 through precommit is the orchestrator's.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/launch_window.ex -- `fits?/3` always true
  Caught-by: packages/lagrange_loop/test/lagrange/loop/launch_window_test.exs -- "a launch past the window waits for the reset"
  Result: with `fits?/3` always true 7 of 10 failed (this test, the runner-level ones among them); reverted, 10 passed.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/launch_window.ex -- an unreadable window defers
  Caught-by: packages/lagrange_loop/test/lagrange/loop/launch_window_test.exs -- "an unreadable window launches as before"
  Result: with the unreadable window deferring 6 of 10 failed (this test among them); reverted, 10 passed.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/launch_window.ex -- the model pick takes sonnet for every task
  Caught-by: packages/lagrange_loop/test/lagrange/loop/launch_window_test.exs -- "a short window moves a mechanical task to sonnet"
  Result: with sonnet taken for every task 4 of 10 failed (this test and the runner-level coding task among them); reverted, 10 passed.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/accounts.ex -- the request's model is not switched to the chosen one
  Caught-by: packages/lagrange_loop/test/lagrange/loop/launch_window_test.exs -- "a mechanical task starts at once on sonnet and the record names the model"
  Result: 1 of 10 failed (only this test); reverted, 10 passed.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- the runner passes no launch to `Accounts.turn`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/launch_window_test.exs -- "a coding task waits for the reset, is recorded deferred and starts after it"
  Result: 2 of 10 failed (this test and the mechanical one); reverted, 10 passed.

## 2. The once-per-window alert (`coding-loop/FR-1878`)

- [x] 2.1 Write `coding-loop/FR-1878/S1` first in the same test file; red on the base, where `health_pass.ex` has no `launch:deferred:` finding. Then the finding (design D5).
  Verify: the same command as 1.1, on 178. Ran in the worktree: the alert test red before the finding (5 of 6 passed), 10 passed after the review fixes; 178 is the orchestrator's.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass.ex -- the key omits the reset, or each deferral opens an item
  Caught-by: packages/lagrange_loop/test/lagrange/loop/launch_window_test.exs -- "three deferrals in a window are one alert"
  Result: with one item per deferral (key without the reset, count 1) the run failed 1 of 10 (this test); reverted, 10 passed.

## 3. Gates

- [x] 3.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000}
  Verify: the 178 gate ran as hotfix launchwin-1201, step:affected of the merged tree bdadcc1eb2eb green (/home/dev2/orch/hotfix-launchwin-1201.check.log); on main bdadcc1eb2 `mix gatehouse.openspec.ids` 0 collisions, `mix openspec.check` exit 0.
