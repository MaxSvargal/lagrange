## 1. An unbuilt native dependency (`coding-loop/FR-10475`)

- [x] 1.1 Write `coding-loop/FR-10475/S1` and `S2` in `packages/gatehouse_openspec/test/gatehouse/open_spec/ready_test.exs`, then run each `:no_shared_object` finding's `fix` once in `WorktreeReady.check/2`, on a build the worktree owns, and check again. {tokens: 30000} {tier: standard}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/ready_test.exs`.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/worktree_ready.ex -- the findings' fixes were not run
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/ready_test.exs:271 -- "a native dependency without its library is compiled once and the check passes" (and :282)

## 2. Environment faults and slots (`coding-loop/FR-12243`, `coding-loop/FR-10472` to `coding-loop/FR-10474`)

- [x] 2.1 Write `coding-loop/FR-12243/S1` and `S2` in `commit_refusal_cause_test.exs`, then make the runner's commit share the retry of the turn's check. {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/commit_refusal_cause_test.exs`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- `committed/5` retried no machine fault
  Caught-by: packages/lagrange_loop/test/lagrange/loop/commit_refusal_cause_test.exs:356 -- "a slot fault at the commit is retried with no ask" (and :303, :345)
- [x] 2.2 Write `coding-loop/FR-10472/S1` and `S2` in `watch_machine_parks_test.exs`, then resume a machine park no restart reaches and keep it out of the inbox until its tries are spent. {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/watch_machine_parks_test.exs test/lagrange/loop/settle_mechanical_stops_test.exs`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/machine_parks.ex -- `resume/3` matched no `harness` run
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_machine_parks_test.exs:295 -- "a machine park in a live loop resumes after its backoff and asks once spent" (and :333)
- [x] 2.3 Write `coding-loop/FR-10473/S1` to `S4` in `watch_slot_room_test.exs` and `run_delivers_answer_test.exs`, then count slots waited for as taken for loops, answers and repairs of main, and let a live loop take its own runs' answers. {tokens: 60000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/watch_slot_room_test.exs test/lagrange/loop/run_delivers_answer_test.exs test/lagrange/loop/parked_slot_test.exs test/lagrange/loop/main_repair_test.exs`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- `slots/2` left the waiting starts out of `free`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_slot_room_test.exs:126 -- "a free slot a live loop still waits for starts no other loop"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- deliveries were not bounded by the pool's free slots
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_slot_room_test.exs:156 -- "an answer takes the free slot before a new loop, and none in a full pool"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- the repair of main was given no room check
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_slot_room_test.exs:172 -- "a repair of main waits for a full pool and gets the next free slot"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- `deliver_own/2` matched no run of the loop
  Caught-by: packages/lagrange_loop/test/lagrange/loop/run_delivers_answer_test.exs:75 -- "a live loop takes its own run's answer between tasks, in its one slot"
- [x] 2.4 Write `coding-loop/FR-10474/S1` in `watch_ends_dead_runs_test.exs`, then excuse a loop whose newest event is its wait for the lander or a slot, up to the silence bound. {tokens: 20000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/watch_ends_dead_runs_test.exs`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- `task_land_queued` left out of the waits
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_ends_dead_runs_test.exs:186 -- "is left alone past the turn bound while its task waits in the land queue"

## 3. Gates

- [x] 3.1 {no-behavior: gate runs; no logic} `MIX_ENV=test mix compile --warnings-as-errors` and `mix gatehouse.openspec.check` exit 0 on the merged tree. {tokens: 10000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
