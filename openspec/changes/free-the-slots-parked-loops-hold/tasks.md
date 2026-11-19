## 1. Slot wait

- [x] 1.1 Write `coding-loop/FR-586/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/slot_wait_test.exs` over a fixture pool of 2 slots and a stubbed clock; both are red on the base, where `Slot.wait/3` prints nothing and never returns. Then give `Slot.wait/3` a `:deadline_ms` and holders in its `:waiting` callback, and have the runner pass a callback that records `slot_wait` and ends the loop `stalled` on a timeout (design D1). Verify S1, S2 and the existing `coding-loop/FR-447` scenarios. Oracle: calling the callback on every retry fails S1's single line; dropping the deadline hangs S2 past its timeout; recording the cause as the task's own fails S2's restart.
  Verify: `mix test test/lagrange/loop/slot_wait_test.exs test/lagrange/loop/slot_test.exs test/lagrange/loop/reap_slots_test.exs` - 10 passed; both new scenarios failed on the base (MatchError, 0/2).
  Fault-injection: `Slot.wait/3` told the callback on every retry (`holders != seen or true`); the watch left `slot_timeout` loops out of its resumable set.
  Caught-by: `coding-loop/FR-586/S1` (`assert [event] = events(loop, "slot_wait")`); `coding-loop/FR-586/S2` (`assert_received {:started, "code", ["c"], _}`).

## 2. Return the slot at a park

- [x] 2.1 Write `coding-loop/FR-587/S1`, `coding-loop/FR-449/S2` and `coding-loop/FR-374/S4` first in `packages/lagrange_loop/test/lagrange/loop/parked_slot_test.exs`; all are red on the base, where a parked loop keeps its slot. Then drop the parked clause from `Runner.release_slot/2` and `Gc`'s sort for slots, writing the kept ref before the slot is detached (design D2). The existing test of `coding-loop/FR-449/S2` asserts the old text; rewrite it with a `Test-Rewrite:` trailer naming this task. Verify the three scenarios and `coding-loop/FR-374/S1` to `S3`. Oracle: detaching before the kept ref is written loses the file and fails S1; keeping the parked clause fails all three.
  Verify: `mix test` of parked_slot, reap_slots, gc_parked, gc_base, answer_worktree, slot, slot_wait, warm_seed, offline_fetch and reviewer_turn tests - 37 passed; the three new scenarios failed before the code (0/3). The old `coding-loop/FR-449/S2` test in reap_slots_test.exs is removed, its scenario now in parked_slot_test.exs as the contract names. A park keeps the diff under its ref at the park (`coding-loop/FR-033`), so S1's own oracle is held by `Gc`'s return: the detach-first fault is caught by S2 and S4.
  Fault-injection: `Gc.return_slot/3` detached the slot before keeping its changes; the parked clause back in `Runner.release_slot` and in `Gc`'s slot holders.
  Caught-by: detach first - `coding-loop/FR-449/S2` and `coding-loop/FR-374/S4` (`git show <ref>:lib/c.ex`); parked clause - `coding-loop/FR-587/S1` (`assert Slot.owner(slot) == nil`), `coding-loop/FR-449/S2` and `coding-loop/FR-374/S4`.
- [ ] 2.2 Write `coding-loop/FR-587/S2` and `S3` first in the same file; S2 is red on the base, where `restore_worktree/5` reuses the recorded slot path that another loop owns. Then make `restore_worktree/5` take a slot through the wait of 1.1 when the recorded slot's owner is not this loop, in the order of `coding-loop/FR-375` (design D3). Verify S2, S3 and `coding-loop/FR-375/S1` to `S3`. Oracle: trusting the recorded path runs the turn in the other loop's slot and fails S2; dropping the answer on a timeout fails S3.

## 3. Watch room

- [ ] 3.1 Write `coding-loop/FR-588/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/watch_slot_room_test.exs`; S1 is red on the base, where `Watch.room/1` subtracts every live loop. Then mark each live loop by whether it holds a worktree, subtract only those, and add the free-slot bound and its reason (design D4). Verify S1, S2 and the existing watch limit scenarios. Oracle: counting every live row fails S1; checking only the machine limit fails S2.

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check`, `openspec validate free-the-slots-parked-loops-hold --strict` and `mix gatehouse.handback`. Verify that each exits 0. {no-behavior: gate runs}
- [ ] 4.2 After the deploy, record on the loop host for one day the live loop rows with no worktree counted toward the limit and the slot-minutes held by parked loops against the proposal's Metric, with `MEASURED <date>` and a row in `docs/agents/measurements.md`. {no-behavior: a measurement}
