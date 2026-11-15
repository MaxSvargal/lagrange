## 1. The settings layer

- [x] 1.1 Write `coding-loop/FR-053/S8` first in `packages/lagrange_loop/test/lagrange/loop/settings_layer_test.exs`; it is red on the base, where `settings/0` carries no `env`. Then add the `env` map to `Lagrange.Loop.Prompt.settings/0`, the one sentence to `system/0`, and rewrite the wait rules of the lane protocol skill. Verify `cd packages/lagrange_loop && mix test test/lagrange/loop/settings_layer_test.exs test/lagrange/loop/soft_limit_test.exs`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/prompt.ex -- the `env` map removed from `settings/0`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/settings_layer_test.exs:10 -- "settings carry the Bash timeouts and keep the PostToolUse hook"

## 2. Gates

- [x] 2.1 Run `mix lagrange.loop rehearse raise-the-loop-bash-timeout`, `MIX_ENV=test mix precommit` and `openspec validate raise-the-loop-bash-timeout --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic}
