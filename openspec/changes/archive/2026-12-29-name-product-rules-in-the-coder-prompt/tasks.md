## 1. Product rules in the coder prompt (`coding-loop/FR-2187`)

- [x] 1.1 {tier: standard} {tokens: 20000} Write `coding-loop/FR-2187/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/coder_rules_test.exs`; then add `coder_rules:` with its checks to `packages/lagrange_loop/lib/lagrange/loop/config.ex` and append the rules after the `source_rules` list of the system prompt in `packages/lagrange_loop/lib/lagrange/loop/prompt.ex`, built once per loop start.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/prompt.ex -- rules left out of the system prompt.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/coder_rules_test.exs -- `coding-loop/FR-2187/S1` (no `kit_case` line).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/config.ex -- a non-string fix accepted.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/coder_rules_test.exs -- `coding-loop/FR-2187/S2` (configuration loads).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/coder_rules_test.exs` green.

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} {tier: gate} {tokens: 2000} Run the gates.
  Verify: `mix format --check-formatted`, `openspec validate name-product-rules-in-the-coder-prompt --strict`, `mix gatehouse.openspec.ids`, `mix openspec.check`, `mix precommit` green.
  Verified 2026-12-11: `mix format --check-formatted` exit 0 after formatting two base test files of `lagrange_host` it reported; `openspec validate name-product-rules-in-the-coder-prompt --strict` valid; `mix gatehouse.openspec.ids` exit 0 (id collisions: 0); `mix openspec.check` exit 0; `mix precommit` green (base 467565d783); `coder_rules_test.exs` green (28 passed, run together with five loop test files).
