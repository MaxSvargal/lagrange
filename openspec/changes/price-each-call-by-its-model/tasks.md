## 1. Prices (`coding-loop/FR-2166`)

- [ ] 1.1 {tier: standard} {tokens: 40000} Write `coding-loop/FR-2166/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/prices_test.exs`, using stream fixtures under `packages/lagrange_loop/test/fixtures/loop/streams/`; then add `Lagrange.Loop.Prices` (`defaults/0` read from `Lagrange.Models`, `from/1`, `validate!/1`, `price/2`) in `packages/lagrange_loop/lib/lagrange/loop/prices.ex`, the `prices:` key to `budget_setting!/1` in `packages/lagrange_loop/lib/lagrange/loop/config.ex`, the call's `message.model` and TTL split to `Stream.call/1` (its dedup by message id of `coding-loop/FR-376` unchanged), and `cost`, `cost_unpriced_tokens` and the output shortfall priced at the entry model to `Stream.figures/2` in `packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/prices.ex -- a one-hour write priced at the five-minute rate.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/prices_test.exs -- `coding-loop/FR-2166/S1` (cost 0.013, not 0.016).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/prices.ex -- an unmatched model priced as the turn's entry model.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/prices_test.exs -- `coding-loop/FR-2166/S4` (cost includes the fable call).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex -- a call with no `message.model` dropped from `cost`.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/prices_test.exs -- `coding-loop/FR-2166/S3` (the call priced by the entry model).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/prices_test.exs test/lagrange/loop/agent/stream_test.exs` green.
- [ ] 1.2 {tier: standard} {tokens: 25000} Write a test for the cost column first in `packages/lagrange_loop/test/lagrange/loop/tokens_test.exs`; then carry `cost` and `cost_unpriced_tokens` into the `turn` events in `packages/lagrange_loop/lib/lagrange/loop/runner.ex` and `packages/lagrange_loop/lib/lagrange/loop/reviewer.ex`, and add cost per closed task to `packages/lagrange_loop/lib/lagrange/loop/tokens.ex`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/tokens.ex -- cost summed over all turns, not per closed task.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/tokens_test.exs -- the cost-per-closed-task row.
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/tokens_test.exs` green.

## 2. The gap check (`coding-loop/FR-2167`)

- [ ] 2.1 {tier: standard} {tokens: 20000} Write `coding-loop/FR-2167/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/prices_test.exs`; then add `cost_gap` to `Stream.figures/2`, skipped when `cost_unpriced_tokens` is above 0 and summed over a turn's invocations, and the week's gap list to `packages/lagrange_loop/lib/lagrange/loop/tokens.ex`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex -- a gap recorded at any size, without the 5% threshold.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/prices_test.exs -- `coding-loop/FR-2167/S2` (a gap recorded for 0.0160 and 0.0162).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/prices_test.exs` green.
- [ ] 2.2 {no-behavior: docs text} {tier: mechanical} {tokens: 5000} Document `budget: [prices:]`, `cost`, `cost_gap` and the defaults' source date in `packages/lagrange_loop/usage-rules.md` and `docs/agents/conventions.md`.

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} {tier: gate} Run the gates.
  Verify: `mix format --check-formatted`, `openspec validate price-each-call-by-its-model --strict`, `mix gatehouse.openspec.ids`, `mix openspec.check`, `mix precommit` green.
