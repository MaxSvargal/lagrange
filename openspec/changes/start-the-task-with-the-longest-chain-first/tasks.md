## 1. The priority

- [ ] 1.1 Write `coding-loop/FR-2115/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/chain_priority_test.exs` with fixture changes carrying cards; S1 is red on the base, which starts by the change count. Then compute the cross-change priority in `packages/lagrange_loop/lib/lagrange/loop/schedule.ex`, order the watch's starts in `watch.ex` and the runner's pick in `runner.ex` by it, and print it in status. Fault-injection plan: count only edges inside a change (caught by S1); ignore priority inside a session (caught by S2). {tokens: 60000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/chain_priority_test.exs test/lagrange/loop/schedule_test.exs` green.

## 2. The queue

- [ ] 2.1 {after: 1.1} Write `coding-loop/FR-2116/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/admission_queue_test.exs` with a fake room rule and a fake clock; S1 is red on the base. Then give `packages/gatehouse/lib/gatehouse/heavy_run/queue.ex` a `priority:` callback setting, order it by priority plus age, route turns and lane starts through it from `packages/lagrange_loop/lib/lagrange/loop/load_admission.ex`, and list it in `mix gatehouse.heavy status`. Fault-injection plan: drop the ageing (caught by S2); admit without room (caught by S3). {tokens: 70000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/admission_queue_test.exs` and `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/heavy_queue_test.exs` green.

## 3. Figures and gates

- [ ] 3.1 {no-behavior: a measurement} Before 1.1 lands, record the waiting share of task time and the longest chain of this repository's loop over the 7 days before from `mix lagrange.loop metrics --chains`, and again 7 days after 2.1 lands, as `MEASURED <date>` in `docs/agents/measurements.md`. Verify: both figures and the command are written there. {tokens: 15000} {tier: standard}
- [ ] 3.2 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate start-the-task-with-the-longest-chain-first --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
