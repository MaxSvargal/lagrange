## 1. The item

- [x] 1.1 Write `coding-loop/FR-431/S1` to `S5` first in `packages/lagrange_loop/test/lagrange/loop/host_idle_test.exs` over a fixture repository with `opts[:load]`, live loops and the limit injected; red on the base, which opens no item. Then add `Limits.load/0`, the `idle_use` and `parked_minutes` keys in `Lagrange.Loop.Config`, and `Health.host_idle/3` called from `Watch` by design D1 and D2. Verify the new test, `health_test.exs` and `limits_test.exs`. Oracle: a use that takes only the load fails S2; a parked time counted from the newest ask fails S3. {tokens: 40000}
Verify: `cd packages/lagrange_loop && MIX_ENV=test mix test test/lagrange/loop/host_idle_test.exs test/lagrange/loop/loop_health_test.exs` -- 28 passed (`health_test.exs` and `limits_test.exs` do not exist; the health items are in `loop_health_test.exs`). Red on the base: 6 of 8.
Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health.ex -- the use takes only the load share.
Caught-by: packages/lagrange_loop/test/lagrange/loop/host_idle_test.exs:108 -- "a busy host opens nothing" failed.
Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health.ex -- the parked time counts from the newest ask of a change.
Caught-by: packages/lagrange_loop/test/lagrange/loop/host_idle_test.exs:126 -- "below the parked threshold, and unprioritized work" failed.

## 2. The figure

- [ ] 2.1 After 1.1, write `coding-loop/FR-432/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/host_idle_metrics_test.exs`; red on the base, which has no such field. Then add `idle_parked_minutes` to `Status.health_metrics/3` by design D5. Verify the new test and the `metrics` tests of `coding-loop/FR-275`. Oracle: a count that ignores the midnight split fails S2. {tokens: 20000}

## 3. One answer per cause

- [ ] 3.1 Write `coding-loop/FR-433/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/answer_cause_test.exs` with a fake agent CLI and fixture asks; red on the base, where `--cause` is unknown. Then add `{:cause, ID}` to `Decide.decide/4` and `answer --cause` to `mix lagrange.loop` and its usage text by design D3. Verify the new test and the existing `answer` tests. Oracle: an answer that reads the members from the listing instead of rebuilding them fails S2. {tokens: 35000}

## 4. `react` under a grant

- [ ] 4.1 After 1.1 and 3.1, write `coding-loop/FR-434/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/host_idle_react_test.exs` with a policy file in a temporary directory and an injected sender; red on the base, which only alarms. Then add `Lagrange.Loop.Policy` and the `host_idle` branch of `IdleRedAlarm.check/1` by design D4. Verify the new test and `idle_red_alarm_test.exs`. Oracle: a match on the shape alone fails S3; an acted key without the opening time answers twice in S1. {tokens: 35000}

## 5. The orchestrator

- [ ] 5.1 After 1.1, write `coding-loop/FR-435/S1` first in `packages/lagrange_loop/test/lagrange/loop/orchestrator_host_idle_test.exs`; red on the base, which sorts by time. Then sort the item first in `Orchestrator.brief/2` by design D6. Verify the new test and `orchestrator_test.exs`. Oracle: a sort by age puts the 08:00 ask first. {tokens: 15000}
- [ ] 5.2 Write `coding-loop/FR-435/S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/orchestrator_skill_test.exs` over the shipped skill file; red on the base. Then add the cycle's first step and the figure to `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md`. Verify the new test. Oracle: a step placed second in the cycle fails S2. {tokens: 10000}

## 6. Gates

- [ ] 6.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate notice-a-loop-host-idle-behind-asks --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000}
