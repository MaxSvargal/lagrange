## 1. Behaviour (`coding-loop/FR-10008`, `coding-loop/FR-10009`)

- [x] 1.1 Write `coding-loop/FR-10008/S1` first in `packages/lagrange_loop/test/release_a_stopped_loops_locks_and_group_the_stall_reasons_test.exs`, red on the base. Then `Claims.tend/2` refreshes the watch's claims of `:unlock` with no locks, and `Watch` passes the changes of its stopped loops that no live loop runs. Fault-injection plan: pass `unlock: []` in `watch.ex`. {tokens: 40000} {tier: standard}
  Verify: `lagrange-lane-run lagrange files:packages/lagrange_loop/test/release_a_stopped_loops_locks_and_group_the_stall_reasons_test.exs` green (run on 178).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex:232 -- passed `unlock: []` to `Claims.tend/2`
  Caught-by: packages/lagrange_loop/test/release_a_stopped_loops_locks_and_group_the_stall_reasons_test.exs:28 -- D waited on the path lock of lib held for change c
- [x] 1.2 Write `coding-loop/FR-10009/S1` in the same file. Then `Health.stall/3` follows the warning with the grouped reasons. Fault-injection plan: drop the reasons from the warning. {tokens: 20000} {tier: standard}
  Verify: the same files run green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health.ex:68 -- replaced `reasons(tick.waiting)` with `""`
  Caught-by: packages/lagrange_loop/test/release_a_stopped_loops_locks_and_group_the_stall_reasons_test.exs:76 -- the warning held no reason line
- [x] 1.3 After 1.1, write `coding-loop/FR-10008/S2` first in the same file, red on the base, where a key whose loop ended keeps refusing the change's start as held by a running loop. Then `Lagrange.Loop.Store.LoopMove.give_back_ended/1` gives back each key of an ended loop with a `key_given_back` event, and `Watch` calls it each tick before it reads the keys. {tokens: 15000} {subject: Give back the keys of ended loops each tick}
  Verify: the same file runs green, S2 red on the base.
  Hand case (owner 2026-12-13): rows of `loop_leases` whose loop had an outcome kept `start_refused` "held by loop X (running)" on RESHER 151, 195 and 237 until deleted by hand.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex:198 -- the tick without `LoopMove.give_back_ended/1` (run on the base, exit 2, 2 of 3)
  Caught-by: packages/lagrange_loop/test/release_a_stopped_loops_locks_and_group_the_stall_reasons_test.exs:66 -- no start of `c`: its start was refused as held by the ended loop

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate release-a-stopped-loops-locks-and-group-the-stall-reasons --strict`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: gate}
  Verified: `mix precommit` ran on 2026-12-29 on tree 7a2f90ce1de6, which holds this change: every step passed or warned but `rule_checks` (two rule lines of `main`, since marked) and `shellcheck` (its binary was not on the PATH), and both passed when run again on tree 035c6baae6d4. On that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions. The lane gate on the check host stopped at `readonly`, silent past 900 s, before its later steps: a full run there moved to task 49.1 of `verify-finished-changes-on-their-hosts`.
