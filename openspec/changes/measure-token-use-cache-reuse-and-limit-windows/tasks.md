## 1. The turn record (`coding-loop/FR-2106`)

- [x] 1.1 Write `coding-loop/FR-2106/S1` first in `packages/lagrange_loop/test/lagrange/loop/turn_tokens_test.exs` over the recorded stream `channel_additional_context.jsonl`; then split each call's cache creation by TTL, add the first call's cache figures and the readings to `Lagrange.Loop.Agent.Stream.figures/2`, and record them with `calls` in the coder's and the reviewer's `turn` event. {tokens: 25000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex -- `cache_write_5m` read from `ephemeral_1h_input_tokens`.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/turn_tokens_test.exs -- `coding-loop/FR-2106/S1` (`cache_write_5m` 4952, not 0).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/turn_tokens_test.exs` green.

## 2. The report (`coding-loop/FR-2107` to `coding-loop/FR-2109`)

- [x] 2.1 Write `coding-loop/FR-2107/S1` first in `packages/lagrange_loop/test/lagrange/loop/tokens_test.exs` and `S2` in `packages/lagrange_loop/test/lagrange/loop/tokens_record_test.exs`; then add `Lagrange.Loop.Tokens` (`load/2`, `report/3`, `lines/1`) and `metrics --tokens` in `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex` and `packages/lagrange_loop/lib/lagrange/loop/commands.ex`. {tokens: 40000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/tokens.ex -- context per call taken over every turn, a turn without `calls` counted as one call.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/tokens_test.exs -- `coding-loop/FR-2107/S1` (A's context per call 3334, not 4002).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/tokens_test.exs test/lagrange/loop/tokens_record_test.exs` green.
- [x] 2.2 Write `coding-loop/FR-2108/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/tokens_test.exs`; then add the hits, the held minutes, `forecast/4` with the learned capacity and the hourly replay. {tokens: 40000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/tokens.ex -- the rate taken over the window since its start instead of the last hour.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/tokens_test.exs -- `coding-loop/FR-2108/S2` (rate 266667, run-out not 15:00).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/tokens_test.exs` green.
- [x] 2.3 Write `coding-loop/FR-2109/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/tokens_test.exs`; then add the affinity and the prefix breaks. {tokens: 20000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/tokens.ex -- every later turn of a change counted warm; every new session counted warm.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/tokens_test.exs -- `coding-loop/FR-2109/S1` (3 warm, not 2) and `coding-loop/FR-2109/S2` (the cold session is a break).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/tokens_test.exs` green.

## 3. Alerts and install (`coding-loop/FR-2110`, `coding-loop/FR-2111`)

- [x] 3.1 Write `coding-loop/FR-2110/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/tokens_record_test.exs`; then add `Tokens.findings/1` and call it from `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex`. {tokens: 30000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/tokens.ex -- the run-out finding raised with no running task run.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/tokens_record_test.exs -- `coding-loop/FR-2110/S2` (`tokens:runout:A:five_hour` found).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/tokens_record_test.exs` green.
- [x] 3.2 Write `coding-loop/FR-2111/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/tokens_record_test.exs`; then record `tokens_day` from `HealthPass.run/2` and add `Tokens.brief_line/2` to the "holds and budget" section of `packages/lagrange_loop/lib/lagrange/loop/orchestrator.ex`. {tokens: 25000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/tokens.ex -- `daily/2` records on every pass.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/tokens_record_test.exs -- `coding-loop/FR-2111/S1` (two `tokens_day` rows).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/tokens_record_test.exs` green.

## 4. Gates

- [x] 4.1 {no-behavior: gate runs; no logic} Run `mix format`, the tests of the touched files, `openspec validate measure-token-use-cache-reuse-and-limit-windows --strict`, `mix gatehouse.openspec.ids` and `mix openspec.check`, and the precommit gate through the lane commit. Verify each exits 0 or names a base finding. {tokens: 10000}

## 5. On the host

- [ ] 5.1 {needs: person} {no-behavior: a measurement on a running loop host} After landing and converging 178: run `mix lagrange.loop metrics --tokens --days 1` on the RESHER loop a day later and compare with the 2026-12-06 hand figures of design.md (2462 calls, 98.0% cache read, 90 k context per call); check the `tokens_day` row and the brief's token line. Verify the turns with no usage are 0 and every account has a `five_hour` line. {tokens: 5000} {tier: standard}
