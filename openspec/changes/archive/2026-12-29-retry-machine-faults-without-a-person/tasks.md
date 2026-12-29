## 1. Behaviour

- [x] 1.1 Write `coding-loop/FR-10465/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/watch_machine_parks_test.exs`, then add the backoff, `machine_retries`, `machine_backoff_minutes` and `spent/2` to `Lagrange.Loop.MachineParks`, `Lagrange.Loop.Config` and `Lagrange.Loop.Watch`, and the machine environments to `park_kind/3` in `Lagrange.Loop.Runner`. {tokens: 40000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/machine_parks.ex -- drop the `backed_off?/4` clause of `machine/5`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_machine_parks_test.exs -- "a machine park past its backoff is retried on an unmoved base, steward or not" starts nothing
- [x] 1.2 Write `coding-loop/FR-10466/S1` first in the same file, then add `Inbox.orphans/2` and `withdraw_orphans/2`, their call in `Watch` after `withdraw_askless/3`, and the count in the brief. {tokens: 20000} {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- restart only the askless runs
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_machine_parks_test.exs -- "a run waiting with no ask in an ended loop is withdrawn and its change starts"
- [x] 1.3 Write `coding-loop/FR-10467/S1` in `packages/lagrange_loop/test/release_a_stopped_loops_locks_and_group_the_stall_reasons_test.exs`; green on the base, which already releases the claim in `Watch.claimed/4`. {tokens: 5000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- `claimed/4` keeps every claim of the watch as it keeps a stopped loop's
  Caught-by: packages/lagrange_loop/test/release_a_stopped_loops_locks_and_group_the_stall_reasons_test.exs -- "a change whose run waits on an ask gives back its claim and its path lock"
- [x] 1.4 Write `coding-loop/FR-10468/S1` first in `packages/lagrange_loop/test/lagrange/loop/steward_delegate_test.exs`, then add the `delegate` kind to `LedgerRule` and its entries to the steward's pass. {tokens: 15000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward.ex -- leave out `delegated/1`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_delegate_test.exs -- "a delegated shape is answered by the steward; another shape is not"
- [x] 1.5 Write `coding-loop/FR-10469/S1` first in `packages/lagrange_loop/test/lagrange/loop/watch_keeps_work_running_test.exs`, then add `moved_since/3` to `Blocked.lift/2` and the hold's time to `held/1`. {tokens: 20000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/blocked.ex -- `lift_reason/4` without its `moved_since/3` clause
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_keeps_work_running_test.exs -- "a change hold is read again once a pin moves on the base"
- [x] 1.6 Write `coding-loop/FR-10470/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/no_third_idle_turn_test.exs`, then add `idle_twice/2` and `idle_park/5` to both clauses of `attempt/4` in `Lagrange.Loop.Runner` and `tree` and `note` to the `turn` event. {tokens: 30000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex:4000 -- the answered clause of `attempt/4` reads `case nil` instead of `idle_twice/2`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/no_third_idle_turn_test.exs:42 -- "two turns with no edit on one tree park the third with an ask naming both notes" gets a third turn
- [x] 1.7 Write `verification/FR-10471/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/person_queue_product_marker_test.exs`, then read `person_markers` in `tasks/3` of `Gatehouse.OpenSpec.PersonQueue`. {tokens: 10000} {tier: standard}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/person_queue.ex -- `tasks/3` without its `marked?/2` term
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/person_queue_product_marker_test.exs -- "an open task carrying a product marker, on its line or a note, is a person item" lists nothing

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} Run `openspec validate retry-machine-faults-without-a-person --strict`, `mix gatehouse.openspec.ids` and `mix openspec.check`, and the precommit of the landing batch. Verify each exits 0. {tokens: 6000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.

## 3. Evidence

- [x] 3.1 {no-behavior: a measurement} A week after the deploy, count on RESHER the machine-fault asks answered by hand per day and the orphan waiting runs, and record them in design.md, `## Evidence`, with `MEASURED <date>`. {tokens: 5000} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}
