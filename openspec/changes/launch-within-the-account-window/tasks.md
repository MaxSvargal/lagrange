## 1. The window reader and the launch gate (`coding-loop/FR-1876`, `coding-loop/FR-1877`)

- [ ] 1.1 Write `coding-loop/FR-1876/S1`, `S2` and `coding-loop/FR-1877/S1` first in `packages/lagrange_loop/test/lagrange/loop/launch_window_test.exs` over fixture use rows and usage records; red on the base, which has no `Lagrange.Loop.LaunchWindow`. Then `launch_window.ex` (design D1 to D4) and its call in the turn and lane launch paths, and the window per account in `limits`.
  Verify: `cd packages/lagrange_loop && nice -n 10 env ELIXIR_ERL_OPTIONS="+S 2" mix test test/lagrange/loop/launch_window_test.exs --max-cases 2`, on 178 through `precommit`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/launch_window.ex -- `fits?/3` always true
  Caught-by: packages/lagrange_loop/test/lagrange/loop/launch_window_test.exs -- "a launch past the window waits for the reset"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/launch_window.ex -- an unreadable window defers
  Caught-by: packages/lagrange_loop/test/lagrange/loop/launch_window_test.exs -- "an unreadable window launches as before"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/launch_window.ex -- the model pick takes sonnet for every task
  Caught-by: packages/lagrange_loop/test/lagrange/loop/launch_window_test.exs -- "a short window moves a mechanical task to sonnet"

## 2. The once-per-window alert (`coding-loop/FR-1878`)

- [ ] 2.1 Write `coding-loop/FR-1878/S1` first in the same test file; red on the base, where `health_pass.ex` has no `launch:deferred:` finding. Then the finding (design D5).
  Verify: the same command as 1.1, on 178.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass.ex -- the key omits the reset, or each deferral opens an item
  Caught-by: packages/lagrange_loop/test/lagrange/loop/launch_window_test.exs -- "three deferrals in a window are one alert"

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000}
