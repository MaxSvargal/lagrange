## 1. Record and return

- [x] 1.1 Write `coding-loop/FR-461/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/answer_record_test.exs` over a fixture repository with a parked run and a fake agent CLI that writes a marker when started; red on the base, which starts it. Then make the default effect of `Decide.decide/4` for a run record only, keep the item open and decided, and print the new lines in `answer/4` and `decide/4` of `Mix.Tasks.Lagrange.Loop` by design D1 and D4. Verify the new test, `decide_test.exs` and the existing `answer` tests. Oracle: a default effect that still calls `Runner.answer/4` starts the marker in S1. {tokens: 40000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/answer_record_test.exs test/lagrange/loop/item_decision_test.exs test/lagrange/loop/answer_fault_test.exs test/lagrange/loop/parked_slot_test.exs test/lagrange/loop/mcp_server_test.exs` (S1 to S3 green; `decide_test.exs` does not exist, `item_decision_test.exs` holds the decision tests).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/decide.ex -- the default effect for a run calls `Runner.answer/4` (the base)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/answer_record_test.exs:40 -- "an answer returns at once" (the agent started and the test timed out at 30 s on the base)

## 2. The watch delivers

- [x] 2.1 After 1.1, write `coding-loop/FR-462/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/watch_deliver_test.exs` with a fake `systemd-run` that records its arguments and injected limit, load and clock; red on the base, which has no delivery pass. Then add the delivery pass to `Watch.tick/2`, the `deliver` task and the `delivery_started` and `delivery_failed` events by design D2 and D3. Verify the new test, `watch_test.exs` and `runner_answer_test.exs`. Oracle: a pass that ignores the live deliveries starts a third unit in S1; a unit without `--slice` fails S2. {tokens: 60000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/watch_deliver_test.exs test/lagrange/loop/watch_test.exs test/lagrange/loop/watch_orphan_resume_test.exs test/lagrange/loop/watch_reap_test.exs` (S1 to S4 green, 0 of 4 on the 1.1 tree; `runner_answer_test.exs` does not exist, the `answer_*_test.exs` files cover `Runner.answer/4`); the whole `lagrange_loop` suite 872 of 874, the two timeouts pass alone at load 34.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- `deliveries/3` takes `room` ready answers, ignoring the live deliveries
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_deliver_test.exs:132 -- "deliveries wait for room" (4 units at the second tick, not 2)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- `systemd_run/5` without `--slice lagrange-runs.slice`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_deliver_test.exs:162 -- "the unit is in the slice"

## 3. The batch

- [x] 3.1 After 1.1, write `coding-loop/FR-463/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/answer_runs_test.exs`; red on the base, where `--runs` is unknown. Then add `--runs` to `answer` and its usage text by design D5. Verify the new test. Oracle: a loop that stops at the first refusal fails S1. {tokens: 20000}

## 4. The skill

- [x] 4.1 After 1.1, state in `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md` that `answer` returns at once and that `log RUN` shows the outcome. Verify the skill file tests in `packages/gatehouse_openspec` pass. {no-behavior: skill text, graded by its existing file tests} {tokens: 8000}

## 5. Gates

- [ ] 5.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate hand-an-answer-back-to-the-watch --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000} {tier: standard}

## 6. A hung delivery ends

- [x] 6.1 Write `coding-loop/FR-1976/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/watch_delivery_bound_test.exs` with the fakes of `watch_deliver_test.exs` and a `systemctl` that records each `stop`; red on the base, which has no bound. Then record `delivery_began` in `Delivery.deliver/3`, add the begin and wall bounds to the watch's delivery pass and `RuntimeMaxSec` to the delivery unit by design D6, with `delivery_begin_minutes` and `delivery_wall_minutes` in the loop settings. Oracle: a pass that reads only the wall bound leaves the unit that never began in S1.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/watch_delivery_bound_test.exs test/lagrange/loop/watch_deliver_test.exs` - 7 passed; S1 to S3 0 of 3 on the base (no `Delivery.began/2`, no bound).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- `past_bound/4` without the begin-bound clause
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_delivery_bound_test.exs:118 -- "a delivery that never begins is ended" (no unit stopped at 16 minutes)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- the delivery unit started without `RuntimeMaxSec`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_delivery_bound_test.exs:148 -- "a delivery past the wall bound is ended"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- `bounded/5` does not stop the live unit
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_delivery_bound_test.exs:118 and :159 -- S1 and S2 (no stop recorded)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/delivery.ex -- `deliver/3` does not record `delivery_began`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_delivery_bound_test.exs:211 -- "the delivery's command marks its beginning before the turn"

- [ ] 6.2 After 6.1, tell which point inside Mix's start a hung delivery waited on: when the begin bound ends a delivery, record in its `delivery_failed` the build lock files of the checkout (each `lock_N`'s port and OS pid, and whether that pid lives) and the unit's last journal line, then read the next occurrence on dev1. If a waiter sits on a probe of a holder that no longer lives, file it with Elixir's Mix (`Mix.Sync.Lock`, 1.20.4) and name the issue here; the trigger itself is `coding-loop/FR-742` of `keep-the-loop-checkout-ready-before-a-command-runs`. {tokens: 30000}
