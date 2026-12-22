## 1. An unbuilt native dependency (`coding-loop/FR-10475`)

- [x] 1.1 Write `coding-loop/FR-10475/S1` and `S2` in `packages/gatehouse_openspec/test/gatehouse/open_spec/ready_test.exs`, then run each `:no_shared_object` finding's `fix` once in `WorktreeReady.check/2`, on a build the worktree owns, and check again. {tokens: 30000}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/ready_test.exs`.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/worktree_ready.ex -- the findings' fixes were not run
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/ready_test.exs:271 -- "a native dependency without its library is compiled once and the check passes" (and :282)

## 2. Environment faults and slots (`coding-loop/FR-10471` to `coding-loop/FR-10474`)

- [ ] 2.1 Write `coding-loop/FR-10471/S1` and `S2` in `commit_refusal_cause_test.exs`, then make the runner's commit share the retry of the turn's check. {tokens: 40000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/commit_refusal_cause_test.exs`.
- [ ] 2.2 Write `coding-loop/FR-10472/S1` and `S2` in `watch_machine_parks_test.exs`, then resume a machine park no restart reaches and keep it out of the inbox until its tries are spent. {tokens: 40000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/watch_machine_parks_test.exs test/lagrange/loop/settle_mechanical_stops_test.exs`.
- [ ] 2.3 Write `coding-loop/FR-10473/S1` to `S4` in `watch_slot_room_test.exs` and `run_delivers_answer_test.exs`, then count slots waited for as taken for loops, answers and repairs of main, and let a live loop take its own runs' answers. {tokens: 60000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/watch_slot_room_test.exs test/lagrange/loop/run_delivers_answer_test.exs test/lagrange/loop/parked_slot_test.exs test/lagrange/loop/main_repair_test.exs`.
- [ ] 2.4 Write `coding-loop/FR-10474/S1` in `watch_ends_dead_runs_test.exs`, then excuse a loop whose newest event is its wait for the lander or a slot, up to the silence bound. {tokens: 20000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/watch_ends_dead_runs_test.exs`.

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} `MIX_ENV=test mix compile --warnings-as-errors` and `mix gatehouse.openspec.check` exit 0 on the merged tree. {tokens: 10000}
