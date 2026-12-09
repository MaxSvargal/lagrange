## 1. Live runs (`coding-loop/FR-2190`)

- [ ] 1.1 {tier: deep} {tokens: 50000} Write `coding-loop/FR-2190/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/stand_live_test.exs` with a stubbed adapter (no real CLI); then add `--live` and `--budget` to `packages/lagrange_loop/lib/mix/tasks/lagrange.stand.ex`: refuse without both, on an unpriced model, or on a loop account's `CLAUDE_CONFIG_DIR`; sum each call's price in `on_call` and halt past the budget; exclude the `:live` tag in `packages/lagrange_loop/test/test_helper.exs`.
  Fault-injection: packages/lagrange_loop/lib/mix/tasks/lagrange.stand.ex -- the budget compared after the session instead of per call.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/stand_live_test.exs -- `coding-loop/FR-2190/S2` (halts on call 3).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/stand_live_test.exs` green.

## 2. Score (`coding-loop/FR-2191`)

- [ ] 2.1 {tier: standard} {tokens: 40000} Write `coding-loop/FR-2191/S1` first in `packages/lagrange_loop/test/lagrange/loop/stand_score_test.exs` over seeded `TaskRun` and `Event` rows; then add `packages/lagrange_loop/lib/lagrange/loop/stand/score.ex` (`of/1`, `group/2`, `compare/2`) and `report` with `--scenario`, `--window`, `--compare KEY` in `packages/lagrange_loop/lib/mix/tasks/lagrange.stand.ex`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/stand/score.ex -- group size not printed.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/stand_score_test.exs -- `coding-loop/FR-2191/S1` (sizes shown).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/stand_score_test.exs` green.

## 3. Tuning (`coding-loop/FR-2192`)

- [ ] 3.1 {tier: deep} {tokens: 55000} Write `coding-loop/FR-2192/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/stand_tuning_test.exs`; then add `packages/lagrange_loop/lib/lagrange/loop/stand/tuning.ex` (open, check after each run, keep, revert), `tune` in `packages/lagrange_loop/lib/mix/tasks/lagrange.stand.ex`, the check in `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex`, and read the tuned settings at turn start in `packages/lagrange_loop/lib/lagrange/loop/runner.ex`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/stand/tuning.ex -- guard checked only at N.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/stand_tuning_test.exs -- `coding-loop/FR-2192/S1` (reverted after one run).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/stand_tuning_test.exs` green.

## 4. Orchestrator tools

- [ ] 4.1 {no-behavior: skill prose} {tier: mechanical} {tokens: 8000} Add `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/references/stand.md`: when to run the scripted catalog, when a live run is worth its budget, how to read `report`, and how to tune under a guard. Add a one-line pointer in that skill's `SKILL.md`.
  Verify: `mix gatehouse.step skills` green.

## 5. Gates

- [ ] 5.1 {no-behavior: gate runs; no logic} {tier: gate} {tokens: 2000} Run the gates.
  Verify: `mix format --check-formatted`, `openspec validate score-and-tune-the-loop-on-live-runs --strict`, `mix gatehouse.openspec.ids`, `mix openspec.check`, `mix precommit` green.
