## 1. Hold per model family (`coding-loop/FR-2168`)

- [x] 1.1 {tier: standard} {tokens: 30000} Write `coding-loop/FR-2168/S1`, `S2`, `S3` and `S5` first in `packages/lagrange_loop/test/lagrange/loop/limit_hold_test.exs`, with a stream fixture `packages/lagrange_loop/test/fixtures/loop/streams/limit_seven_day_opus.jsonl`; then return the family from `Stream.limit/1` in `packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex`, place `limit:<account>@<family>` in `packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex`, add `until/2` beside the account-wide `until/1`, keep every window's reading in `observe/2` and return them per account and window from `uses/0`, refuse an account path with `@` in `packages/lagrange_loop/lib/lagrange/loop/config.ex`, and in `packages/lagrange_loop/lib/lagrange/loop/accounts.ex` and `packages/lagrange_loop/lib/lagrange/loop/runner.ex` wait only on the holds of the turn's entry family (the escalation entry included); in `runner.ex` record a held task and the later open tasks of its change as skipped through the existing skip path and go on with the run's other changes.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex -- every `seven_day*` type placing `limit:<account>`.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/limit_hold_test.exs -- `coding-loop/FR-2168/S1` (no sonnet turn starts).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex -- `until/1` returning family holds too.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/limit_hold_test.exs -- `coding-loop/FR-2168/S5` (the account not taken).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- start `a` 1.2 while `a` 1.1 is held.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/limit_hold_test.exs -- `coding-loop/FR-2168/S1` (`a` 1.2 is recorded skipped).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/limit_hold_test.exs` green.
- [x] 1.2 {tier: standard} {tokens: 25000} Write `coding-loop/FR-2168/S4` first in `packages/lagrange_loop/test/lagrange/loop/tokens_test.exs`; then split `@<family>` from the target in `packages/lagrange_loop/lib/lagrange/loop/tokens.ex:100`, `packages/lagrange_loop/lib/lagrange/loop/account_state.ex`, `packages/lagrange_loop/lib/lagrange/loop/forecast.ex:263` and `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex:485-590`, read the new shape of `uses/0` in `packages/lagrange_loop/lib/lagrange/loop/launch_window.ex:226`, `packages/lagrange_loop/lib/lagrange/loop/state_reporter.ex:460` and `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:2227`, and add the per-model windows to the window lists of `tokens.ex`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/tokens.ex -- the account read as `<account>@opus`.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/tokens_test.exs -- `coding-loop/FR-2168/S4` (a new account row named with `@opus`).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/tokens_test.exs test/lagrange/loop/forecast_test.exs test/lagrange/loop/launch_window_test.exs` green.

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} {tier: gate} Run the gates.
  Verify: `mix format --check-formatted`, `openspec validate hold-only-the-model-a-weekly-limit-names --strict`, `mix gatehouse.openspec.ids`, `mix openspec.check`, `mix precommit` green.
