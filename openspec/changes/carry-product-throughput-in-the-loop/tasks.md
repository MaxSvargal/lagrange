## 1. One roadmap per withdraw (`coding-loop/FR-2233`)

- [ ] 1.1 Write `coding-loop/FR-2233/S1` in `packages/lagrange_loop/test/lagrange/loop/withdraw_test.exs`; then let `Gatehouse.OpenSpec.Ready.held/3` take a roadmap, `Lagrange.Loop.Tasks.pick/3` pass `:roadmap`, `Lagrange.Loop.Inbox.withdraw/3` build it once for its runs unless given, and `Lagrange.Loop.Watch` give the tick's. {tokens: 15000}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/withdraw_test.exs test/lagrange/loop/held_task_start_test.exs` green.

## 2. A wait line spells each change once (`coding-loop/FR-2234`)

- [ ] 2.1 Write `coding-loop/FR-2234/S1` in `packages/lagrange_loop/test/lagrange/loop/loop_health_test.exs`; then thread `seen` through the siblings of `Lagrange.Loop.Watch`'s `blockers/4`. {tokens: 10000}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/loop_health_test.exs` green.

## 3. A held run names its hold (`coding-loop/FR-2235`)

- [ ] 3.1 Write `coding-loop/FR-2235/S1` in `packages/lagrange_loop/test/lagrange/loop/watch_keeps_work_running_test.exs`; then let `Lagrange.Loop.Watch`'s line of a change whose newest loop ended with open tasks name a held run's hold from `Lagrange.Loop.Blocked.held/1`, and prefer an asking run. {tokens: 10000}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/watch_keeps_work_running_test.exs test/lagrange/loop/item_decision_test.exs` green.

## 4. Gates

- [ ] 4.1 {no-behavior: gate runs; no logic} Run `mix format`, `openspec validate carry-product-throughput-in-the-loop --strict`, `mix gatehouse.openspec.ids`, `mix openspec.check` and the precommit gate. Verify each exits 0. {tokens: 5000}
