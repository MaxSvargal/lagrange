## 1. The loop's states

- [x] 1.1 Write `coding-loop/FR-294/S1` and `coding-loop/FR-294/S2` first in `packages/lagrange_loop/test/lagrange/loop/live_loop_test.exs`; red while `finish` overwrites any outcome; S2 holds what main already does (SCR-001). Then add the move table, its error return and `:stopped` by design D4, with no migration of `outcome`, and change `live`, `gc.ex`, `log.ex` and every `Ash.update!` caller of `finish` to handle the error. Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test`. {tokens: 50000}
  Fault-injection plan: drop the move check so the refused move raises; S1 fails on the raise. Return `:ok` on a refused move; S1 fails on the missing error. Write `running` on start; S2 fails on the stored outcome.
  Oracle: the row's `outcome` read back from the database, not the action's return value.
  Fault-injection: (a) `LoopMove.finish/2` through `Ash.update!`; (b) the refused move adds no error; (c) `start` sets `outcome` to `running`.
  Caught-by: (a) coding-loop/FR-294/S1 (the crash handler raises out of `Watch.run_started/3`); (b) coding-loop/FR-294/S1 (the second finish returns `{:ok, _}`); (c) coding-loop/FR-294/S2 (stored outcome `running`, not NULL), live_loop_test.exs.
  Verified 2026-11-25: live_loop_test 2 green (S1 red on the base: no `transition_refused`; S2 green on the base, as SCR-001 says); the finish callers' tests (loop_health, stall_retry_prompt, watch_reap, reap_slots, watch_orphan_resume, watch_slot_room, hand_back, platform_crash, watch_orphan, stop, outcome, orphaned_in_progress, slot_wait, watch_refusal, gc, gc_parked, status) 90 green. `live`, `gc.ex` and `log.ex` already read no outcome as running and needed no edit. The whole package suite was not run (130 at load 60+).

## 2. One live loop per change

- [ ] 2.1 Write `coding-loop/FR-293/S1`, `coding-loop/FR-293/S2`, `coding-loop/FR-293/S5` and `coding-loop/FR-293/S6` first in `live_loop_test.exs`, S2 with two `Task.async` starts on separate sandbox connections; red while both record, while `waiting` gives the lease back and while a waiting loop with no open run stays live. Then add `Lease`, the `start` and `finish` changes, `park` and `resume`, the `refused` action and the settle pass by design D1, D2 and D4, and the start's leaving out of the changes a `waiting` loop holds (SCR-005, design D1), under which `coding-loop/FR-363/S1` stays green. Rewrite, each with a `Test-Rewrite:` trailer and not their assertions, the fixtures that make two live loops of one change, or tick and then run without the tick's loop (parked_task_hold, inbox_same_ask, withdraw, same_ask, watch_orphan, orphaned_in_progress, loop_health, watch_refusal, line, line_affinity, ask_row, spend, plan). Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/live_loop_test.exs test/lagrange/loop/parked_task_hold_test.exs`. {tokens: 60000}
  Fault-injection plan: remove the identity from `Lease`; S2 records two loops. Give the lease back on `park`; S5 records a second loop. Skip the settle pass; S6 is refused. Leave no change out at the start; FR-363/S1 is refused. Leave out a change a `running` loop holds; S1 starts D.
  Oracle: `SELECT count(*) FROM loops WHERE (outcome IS NULL OR outcome = 'waiting') AND 'C' = ANY(changes)` is 1, and S6's outcome read back from the database.
- [ ] 2.2 Write `coding-loop/FR-293/S3` first in `packages/lagrange_loop/test/lagrange/loop/simulation_test.exs` with the `duplicate_tick` fault kind of design D9, and `coding-loop/FR-293/S7` in `live_loop_test.exs`; red while the second tick raises or starts C, and while two deliveries of one loop start in one tick. Then handle the refusal in `Watch.launch/7` by design D3, and start one delivery per loop by design D1. Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/simulation_test.exs`. {tokens: 30000}
  Fault-injection plan: let `launch/7` use `Ash.create!`; S3 fails on a crashed tick. Start every delivery with room; S7 sees two.
  Oracle: `World.check!/2` after each tick, and the event count.
- [ ] 2.3 Write `coding-loop/FR-293/S4` first in `live_loop_test.exs` with two loops inserted as running before the migration; red while both stay live. Then add the lease backfill for loops live by `coding-loop/FR-293`, newest first, and the duplicate stop by design D5; the settle pass of 2.1 lands first. Verify as in 2.1. {tokens: 40000}
  Fault-injection plan: finish the duplicate before keeping its diff; S4 fails on the missing ref.
  Oracle: the run's ref tree holds the uncommitted file.

## 3. Lease liveness and fencing

- [ ] 3.1 Write `coding-loop/FR-301/S1`, `coding-loop/FR-301/S2` and `coding-loop/FR-301/S4` first in `packages/lagrange_loop/test/lagrange/loop/lease_test.exs`, with lease times written directly; red while the orphan pass reads only process ids. Then add the keeper, `renew`, the expiry rules of `park` and `resume`, and the lapse sweep by design D6. Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/lease_test.exs`. {tokens: 50000}
  Fault-injection plan: let the sweep take `waiting` loops whose `expires_at` is nil as lapsed; S4 fails on the reap. Fault the running run in the sweep; S2 finds it `failed`, not on the orphan ask.
  Oracle: the `orphaned` events, the runs' states and the lease rows read back from the database.
- [ ] 3.2 Write `coding-loop/FR-301/S3` first in `lease_test.exs`, with A's runner holding epoch 1 after B took epoch 2; red while A's write lands. Then add the `epoch` argument and its check to the runner's store actions by design D7. Verify as in 3.1. {tokens: 50000}
  Fault-injection plan: check the epoch outside the action's transaction, with a lease move between check and write; S3 fails on the changed run.
  Oracle: the run's state and B's row read back, and the `fenced` event's epochs.

## 4. Backoff

- [x] 4.1 Write `coding-loop/FR-302/S1`, `coding-loop/FR-302/S2` and `coding-loop/FR-302/S3` first in `packages/lagrange_loop/test/lagrange/loop/backoff_test.exs`, with loop rows, `finished_at` and `handed_back` events written directly; red while the watch starts C at once. Then add `finished_at` and the start check for a handed-back change by design D8, and the deadline in `status`. Verify with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/backoff_test.exs`. {tokens: 40000}
  Fault-injection plan: count every `failed` loop of C, not the leading ones; a `converged` loop between failures leaves the wait long and a test of the reset fails. Apply the check in `Runner.start/7`; S3 fails on the refused run. Apply it to a change not handed back; the `coding-loop/FR-273/S1` test in the watch tests fails on the late start.
  Oracle: the loop rows the watch created, not its log.
  Fault-injection: (a) n counts every `failed` loop of C; (b) a person's run throws while C backs off; (c) the wait applies to every change whose newest loop failed, handed back or not.
  Caught-by: (a) coding-loop/FR-302/S1 "a loop that ends otherwise ends the row of failures" (backoff_test.exs, C not started); (b) coding-loop/FR-302/S3 (backoff_test.exs, no run); (c) coding-loop/FR-273/S1 "a first unit failure is recorded, released and retried" and three more loop_health_test.exs tests (late start).
  Verified 2026-11-25: backoff_test 4 green (S1 and S3 red on the base once `finished_at` existed: C started at once, nothing printed). hand_back_test's failed loops now finish a minute in the past (`Test-Rewrite:`): under FR-302 a change handed back the second it failed waits 10 s. Regression: hand_back, platform_crash, loop_health, status, watch*, orphan, stop, outcome, gc, slot_wait, runner_from, plan_status 118 green; the 44-file wide set in the report. The migration only adds `finished_at`: the backfill to `inserted_at` of design D8 is an `UPDATE` that `migrations.check` withholds as unclassifiable, and a row with no `finished_at` reads as not backing off, which is what the backfill gave every row finished more than 5 minutes before the deploy.

## 5. Gates

- [ ] 5.1 Run `mix precommit` and `mix openspec.check`. Verify both green.
