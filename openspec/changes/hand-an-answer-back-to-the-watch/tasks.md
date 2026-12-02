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

- [ ] 4.1 After 1.1, state in `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md` that `answer` returns at once and that `log RUN` shows the outcome. Verify the skill file tests in `packages/gatehouse_openspec` pass. {no-behavior: skill text, graded by its existing file tests} {tokens: 8000}

## 5. Gates

- [ ] 5.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate hand-an-answer-back-to-the-watch --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000}
