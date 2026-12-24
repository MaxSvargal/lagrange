## 1. Alert an undelivered answer

- [ ] 1.1 Write `coding-loop/FR-2155/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/health_pass_undelivered_test.exs` with the setup of `health_pass_test.exs`, red on the base, which raises nothing for S1. Then add `undelivered/2` and its limit `undelivered_minutes` to `Lagrange.Loop.HealthPass` (design D1). Fault-injection plan: age the answer from the ask instead of the decision; a fresh decision on an old ask alerts at once. Second: treat an absent tick row as fresh; S1 names no missing watch. Oracle: counting delivered answers fails S3. {tokens: 25000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/health_pass_undelivered_test.exs test/lagrange/loop/health_pass_test.exs` green.

## 2. Alert a slow tick

- [ ] 2.1 Write `coding-loop/FR-2156/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/health_pass_slow_tick_test.exs`, red on the base, whose tick row has no lengths. Then pass the tick's length and hot frames from `watch_ticks/4` to `HealthPass.ticked/4` and keep the last entries (design D2), add `slow/2` with `slow_ticks` and `tick_budget_seconds`, and the last tick in the `watch:ROOT` finding (design D3). Fault-injection plan: alert on the last tick alone; S2 alerts. Second: keep only the newest entry; S1 cannot see three. Oracle: naming the first frame instead of the highest share fails S1. {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/health_pass_slow_tick_test.exs test/lagrange/loop/health_pass_test.exs` green.

## 3. Gates

- [ ] 3.1 Run `mix openspec.check` and `openspec validate alert-an-undelivered-answer-and-a-slow-watch-tick --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 6000} {tier: standard}
