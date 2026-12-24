## 1. Reproduce and give a stale decision back

- [ ] 1.1 On dev1, read the events of the 29 deliveries that failed on 2026-11-21 (`delivery_started`, `delivery_failed`, `parked`, the runs' states and the units' journal) and class each by its path: killed while `running`, parked again after the decision, or run ended. Record the counts and the query under this task and in `docs/agents/measurements.md` as `MEASURED <date>`; count the waiting runs whose task is ticked on `main` the same hour. A path that `coding-loop/FR-736` does not name becomes an SCR before 1.2. Verify: the classes, counts and query are written here. {tokens: 25000} {no-behavior: a measurement} {tier: standard}
- [x] 1.2 After 1.1, write `coding-loop/FR-736/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/stale_decision_test.exs` over runs, items and delivery and park events built in the store, with stubbed unit liveness; S1 and S2 are red on the base, which refuses the second decision and records nothing. Then add the read to `Watch.deliveries/3` and `Lagrange.Loop.Delivery`. Oracle: a staleness check that compares ask text keeps the item of S1 decided when the coder asked the same words again. {tokens: 70000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/stale_decision_test.exs test/lagrange/loop/watch_deliver_test.exs` green, S1 and S2 red on the base.
  Built ahead of 1.1 (a dev1 measurement this lane cannot take). A park records a `parked` event; a decision older than the run's newest park and last delivery event is given back. Not run here (operator mode): the orchestrator's end-of-batch gate runs it.
  Fault-injection: compare ask text instead of the `parked` event. / Caught-by: `coding-loop/FR-736/S1`.

## 2. Ask items follow their runs

- [x] 2.1 Write `coding-loop/FR-737/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/ask_item_close_test.exs`; S1 is red on the base, where `decide` does not find the item. Then let `Decide.find_item/2` read items with any target, close items of ended runs at the tick, and close them in `decide` with the reason. Oracle: a close that reads `state == :failed` only keeps the converged run's item of S2 open. {tokens: 50000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/ask_item_close_test.exs test/lagrange/loop/item_decision_test.exs` green.
  Not run here (operator mode): the orchestrator's end-of-batch gate runs it.
  Fault-injection: close only `failed` runs' items at the tick. / Caught-by: `coding-loop/FR-737/S2`.

## 3. Withdraw what is done or stopped

- [x] 3.1 Write `coding-loop/FR-738/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/withdraw_done_on_main_test.exs` over a mirror built with git in a temp dir whose `main` ticks the task while the checkout does not; S1 is red on the base. Then pass the tree of the mirror's `main` to `Inbox.withdraw/2` from the watch, `status` and `inbox`, and withdraw ticked and archived tasks with the reason. Oracle: a withdraw that reads the checkout keeps the run of S1 waiting. {tokens: 60000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/withdraw_done_on_main_test.exs` green.
  Not run here (operator mode): the orchestrator's end-of-batch gate runs it.
  Fault-injection: read the checkout's tasks files instead of `main`. / Caught-by: `coding-loop/FR-738/S1`.
- [ ] 3.2 After 2.1, write `coding-loop/FR-739/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/withdraw_command_test.exs`; S1 is red on the base, which has no `withdraw` command. Then add `withdraw RUN [--reason]` to `mix lagrange.loop` over `Inbox.withdraw_run/3` and withdraw a stopped loop's waiting runs in `Lagrange.Loop.Stop`. Oracle: a command that matches the prefix among all runs withdraws the failed run of S2. {tokens: 50000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/withdraw_command_test.exs` green.
  Partial: `withdraw RUN [--reason]` and `coding-loop/FR-739/S1`, `S2` are built. The stop half (`S3`) is open: withdrawing a stopped loop's runs contradicts `coding-loop/FR-395/S1`, whose test asserts the stopped run stays `waiting` with the `--from` ask; it needs an SCR on FR-395 first.

## 4. A blocked run's answer

- [x] 4.1 After 1.2, write `coding-loop/FR-740/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/blocked_answer_test.exs` with a stubbed `Runner.answer/4` that fails the test when called for S1; S1 is red on the base, which resumes the coder. Then withdraw a run whose decided ask is a current skip reason or a person-red ask in `Lagrange.Loop.Delivery`. Oracle: a block check that matches any ask containing `waits for` withdraws a coder's design question that quotes those words. {tokens: 40000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/blocked_answer_test.exs` green.
  Not run here (operator mode): the orchestrator's end-of-batch gate runs it.
  Fault-injection: a block check that matches any ask containing `waits for` / Caught-by: coding-loop/FR-740/S2

## 5. Gates

- [ ] 5.1 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate close-every-ask-its-run-can-no-longer-take --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
