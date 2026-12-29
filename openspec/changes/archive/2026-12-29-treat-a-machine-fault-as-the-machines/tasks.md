## 1. Machine faults (`coding-loop/FR-10195` to `coding-loop/FR-10198`)

- [x] 1.1 Read a machine fault with `Blocked.env_fault/1` and settle it as `environment`: retry, then alert the orchestrator (`coding-loop/FR-10195/S1`). Verify: `mix test test/lagrange/loop/settle_test.exs` in `packages/lagrange_loop`. {tier: standard} {tokens: 40000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/settle.ex -- the machine fault branch of ask/3 is never taken
  Caught-by: packages/lagrange_loop/test/lagrange/loop/settle_test.exs -- "a machine fault is retried on a fresh slot, then alerts the orchestrator, never the person"
- [x] 1.2 Share the slot with the pool group after the deps sync (`coding-loop/FR-10196/S1`). Verify: `mix test test/bring_a_slots_git_deps_to_its_lock_before_a_turn_test.exs` in `packages/lagrange_loop`. {tier: standard} {tokens: 20000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/slot_deps.ex -- the Slot.share call after the deps sync removed
  Caught-by: packages/lagrange_loop/test/bring_a_slots_git_deps_to_its_lock_before_a_turn_test.exs -- "what the sync writes into a pooled slot's deps is shared with the pool group"
- [x] 1.3 Settle, and let the orchestrator answer, a machine ask escalated to the person (`coding-loop/FR-10197/S1`, `coding-loop/FR-10197/S2`). Verify: `mix test test/lagrange/loop/settle_test.exs` in `packages/lagrange_loop`. {tier: standard} {tokens: 30000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/decide.ex -- a machine ask escalated to the person is no longer the orchestrator's to answer
  Caught-by: packages/lagrange_loop/test/lagrange/loop/settle_test.exs -- "a machine ask already escalated to the person is the runner's and the orchestrator's"
- [x] 1.4 Close an orphan alert once its run no longer waits on its orphan ask (`coding-loop/FR-10198/S1`). Verify: `mix test test/lagrange/loop/watch_orphan_resume_test.exs` in `packages/lagrange_loop`. {tier: standard} {tokens: 30000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- the watch's close_alerts call removed
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_orphan_resume_test.exs -- "an orphan alert closes once its run no longer waits on the orphan ask"
- [x] 1.5 A docker daemon or test database the host routes to a seat is the machine fault `test_db` (`coding-loop/FR-10195/S2`). Verify: `mix test test/lagrange/loop/settle_test.exs` in `packages/lagrange_loop`. {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/blocked.ex -- the `test_db` row of `@faults` removed; the recorded asks read as no fault
  Caught-by: packages/lagrange_loop/test/lagrange/loop/settle_test.exs -- a missing docker daemon or test database is the machine's, never the person's
