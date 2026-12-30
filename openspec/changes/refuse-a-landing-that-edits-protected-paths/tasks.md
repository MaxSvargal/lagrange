## 1. The guards block at a landing

- [x] 1.1 Write `landing/FR-012/S1` and `S2` first in `packages/gatehouse/test/gatehouse/hotfix_land_batch_test.exs` with the real guards and the caller an orchestrator, red on `main`; then run the guards step of `packages/gatehouse/lib/gatehouse/hotfix_land.ex` as an agent. {tokens: 20000} {tier: standard}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/hotfix_land_batch_test.exs` is green.
  Fault-injection: packages/gatehouse/lib/gatehouse/landing.ex -- the guards take the actor of the caller instead of an agent
  Caught-by: packages/gatehouse/test/gatehouse/hotfix_land_batch_test.exs -- "an agent edit of a protected path stays out, and the other branch lands"
- [x] 1.2 Write `landing/FR-012/S1` and `S2` for `mix lagrange.ship` first in `ops/test/land_test.exs`, red on `main`; then run the same guards after compile in `ops/lib/ship.ex`, and keep `coding-loop/FR-256/S1` to `S5` green. {tokens: 25000} {tier: standard}
  Verify: `cd ops && mix test test/land_test.exs` is green.
  Fault-injection: packages/gatehouse/lib/gatehouse/landing.ex -- the guards take the actor of the caller instead of an agent
  Caught-by: ops/test/land_test.exs -- "ship: an agent's edit of a protected path stays out, the next branch lands"

## 2. The skills

- [x] 2.1 Write `landing/FR-013/S1` first in `packages/gatehouse_openspec/test/claude_plugin/lane_commands_skill_test.exs`, red on `main`; then name `mix gatehouse.hotfix.land BRANCH...` in the landing lines of the orchestrator and reviewer skills, and fit the assertion of `coding-loop/FR-10013/S1` in `packages/gatehouse_openspec/test/claude_plugin_test.exs`. {tokens: 25000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && mix test test/claude_plugin_test.exs test/claude_plugin` is green.
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/practices.md -- a landing line names only the platform's command
  Caught-by: packages/gatehouse_openspec/test/claude_plugin/lane_commands_skill_test.exs -- "landing/FR-013/S1 a line that names the platform's landing task names the product's too"

## 3. Gates

- [x] 3.1 Run `mix precommit` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic} {tier: gate}
