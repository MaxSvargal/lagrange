## 1. Hold per model family (`coding-loop/FR-2168`)

- [ ] 1.1 {tier: standard} {tokens: 30000} Write `coding-loop/FR-2168/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/limit_hold_test.exs`, with a stream fixture `packages/lagrange_loop/test/fixtures/loop/streams/limit_seven_day_opus.jsonl`; then return the family from `Stream.limit/1` in `packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex`, place `limit:<account>@<family>` in `packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex`, keep every window's reading in `observe/2`, and in `packages/lagrange_loop/lib/lagrange/loop/accounts.ex` and `packages/lagrange_loop/lib/lagrange/loop/runner.ex` wait only on the holds of the turn's entry family and pick the next ready task whose entry is free.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex -- every `seven_day*` type placing `limit:<account>`.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/limit_hold_test.exs -- `coding-loop/FR-2168/S1` (no sonnet turn starts).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/limit_hold_test.exs` green.
- [ ] 1.2 {tier: standard} {tokens: 25000} Write `coding-loop/FR-2168/S3` first in `packages/lagrange_loop/test/lagrange/loop/tokens_test.exs`; then split `@<family>` from the target in `packages/lagrange_loop/lib/lagrange/loop/tokens.ex:100`, `packages/lagrange_loop/lib/lagrange/loop/account_state.ex`, `packages/lagrange_loop/lib/lagrange/loop/forecast.ex:263` and `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex:485-590`, and add the per-model windows to the window lists of `tokens.ex`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/tokens.ex -- the account read as `<account>@opus`.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/tokens_test.exs -- `coding-loop/FR-2168/S3` (a new account row named with `@opus`).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/tokens_test.exs test/lagrange/loop/forecast_test.exs` green.

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} {tier: gate} Run `mix format --check-formatted`, `openspec validate hold-only-the-model-a-weekly-limit-names --strict`, `mix gatehouse.openspec.ids` and `mix openspec.check`, and the precommit gate.
