## 1. Behaviour (`coding-loop/FR-10008`, `coding-loop/FR-10009`)

- [x] 1.1 Write `coding-loop/FR-10008/S1` first in `packages/lagrange_loop/test/release_a_stopped_loops_locks_and_group_the_stall_reasons_test.exs`, red on the base. Then `Claims.tend/2` refreshes the watch's claims of `:unlock` with no locks, and `Watch` passes the changes of its stopped loops that no live loop runs. Fault-injection plan: pass `unlock: []` in `watch.ex`. {tokens: 40000} {tier: standard}
  Verify: `lagrange-lane-run lagrange files:packages/lagrange_loop/test/release_a_stopped_loops_locks_and_group_the_stall_reasons_test.exs` green (run on 178).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex:232 -- passed `unlock: []` to `Claims.tend/2`
  Caught-by: packages/lagrange_loop/test/release_a_stopped_loops_locks_and_group_the_stall_reasons_test.exs:28 -- D waited on the path lock of lib held for change c
- [x] 1.2 Write `coding-loop/FR-10009/S1` in the same file. Then `Health.stall/3` follows the warning with the grouped reasons. Fault-injection plan: drop the reasons from the warning. {tokens: 20000} {tier: standard}
  Verify: the same files run green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health.ex:68 -- replaced `reasons(tick.waiting)` with `""`
  Caught-by: packages/lagrange_loop/test/release_a_stopped_loops_locks_and_group_the_stall_reasons_test.exs:76 -- the warning held no reason line

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate release-a-stopped-loops-locks-and-group-the-stall-reasons --strict`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: gate}
