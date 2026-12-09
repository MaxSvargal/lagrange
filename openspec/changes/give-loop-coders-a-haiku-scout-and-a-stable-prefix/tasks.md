## 1. A recorded stream

- [ ] 1.1 {no-behavior: records a fixture} {tier: mechanical} {tokens: 10000} Run one coder turn by hand with `--tools` holding `Agent` and a `scout` agent on `haiku`, ask it to use the scout once, and keep the stream as `packages/lagrange_loop/test/fixtures/loop/streams/scout_call.jsonl`; note in design.md whether `result.usage` includes the scout's tokens.

## 2. The scout (`coding-loop/FR-2160`, `coding-loop/FR-2161`)

- [ ] 2.1 {tier: standard} {tokens: 30000} Write `coding-loop/FR-2160/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/scout_test.exs`; then add `Agent` to the coder's tools in `packages/lagrange_loop/lib/lagrange/loop/role_prompt.ex`, the scout model to `packages/lagrange_loop/lib/lagrange/loop/config.ex`, the `--agents` and deny arguments to `packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex`, the subagent model variable to the turn's environment and the scout line to the coder's system prompt in `packages/lagrange_loop/lib/lagrange/loop/prompt.ex`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex -- the scout arguments added for every role.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/scout_test.exs -- `coding-loop/FR-2160/S1` (reviewer argv holds `Agent`).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/scout_test.exs` green.
- [ ] 2.2 {tier: standard} {tokens: 30000} Write `coding-loop/FR-2161/S1` first in `packages/lagrange_loop/test/lagrange/loop/turn_tokens_test.exs` over `scout_call.jsonl`; then split the scout's figures in `packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex`, record them in the `turn` event and add the `scout` rows to `packages/lagrange_loop/lib/lagrange/loop/tokens.ex`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex -- scout calls also counted in the coder's figures.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/turn_tokens_test.exs -- `coding-loop/FR-2161/S1` (coder figures include the scout's).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/turn_tokens_test.exs test/lagrange/loop/tokens_test.exs` green.

## 3. The prefix (`coding-loop/FR-2162`)

- [ ] 3.1 {tier: standard} {tokens: 20000} Write `coding-loop/FR-2162/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/stable_prefix_test.exs`; then add the flag to the coder's argv in `packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex`, the three variables to `settings/1` in `packages/lagrange_loop/lib/lagrange/loop/prompt.ex` and `bash_output_chars` to `packages/lagrange_loop/lib/lagrange/loop/config.ex`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/prompt.ex -- the `env` map replaced, dropping `BASH_DEFAULT_TIMEOUT_MS`.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/stable_prefix_test.exs -- `coding-loop/FR-2162/S1` (`BASH_DEFAULT_TIMEOUT_MS` missing).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/stable_prefix_test.exs` green.
- [ ] 3.2 {no-behavior: a setting value} {tier: mechanical} {tokens: 3000} Remove `session_tokens: 400_000` from the `loop:` section of `.gatehouse.exs` so Lagrange takes the platform's `220_000`.

## 4. Gates

- [ ] 4.1 {no-behavior: gate runs; no logic} {tier: gate} Run `mix format --check-formatted`, `openspec validate give-loop-coders-a-haiku-scout-and-a-stable-prefix --strict`, `mix gatehouse.openspec.ids` and `mix openspec.check`, and the precommit gate

## 5. On the host

- [ ] 5.1 {needs: person} {no-behavior: a measurement on a running loop host} {tier: mechanical} A day after converging 217: compare first-call cache write, scout share and tokens per closed task in `mix lagrange.loop metrics --tokens --days 1` with the 2026-12-08 figures of design.md
