## 1. A close needs a moved tree

- [ ] 1.1 Write `coding-loop/FR-813/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/no_edit_close_test.exs` with a scripted agent and a stubbed passing gate; S1 is red on the base, where the no-edit turn is ticked. Then add the check of design D1 before `close/6` in `Lagrange.Loop.Runner`. Verify S1 to S3 and the existing `coder-sessions` close tests. Oracle: a check that reads only the `edited` figure and not the tree passes S1 for a turn that ran `git checkout` on a file and fails nothing; a check that refuses every no-edit close fails S2 on the gate task. {tier: standard}
  Fault-injection plan: drop the D1 check, and S1 fails on the ticked 2.1; drop the `Run ` exception, and S2 fails on the unticked 5.1.

## 2. Findings keyed by file, line and message

- [ ] 2.1 Write `coding-loop/FR-814/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/ladder_key_test.exs` with a fixture repository and a scripted red gate; S1 is red on the base, where it stalls with `one finding failed three times`. Then key the ladder as design D2 says. Verify S1, S2 and the existing ladder tests. Oracle: keying by file and line but still counting empty-message findings outside the diff stalls S1; treating every empty-message finding as the machine's parks S2 instead of stalling. {tier: standard}
  Fault-injection plan: restore the `{file, message}` key, and S1 stalls; drop the diff test, and S2 parks as the machine's.

## 3. An answer that ends a change finishes it

- [ ] 3.1 Write `coding-loop/FR-815/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/answer_finish_test.exs` with a scripted agent and a fake land step; S1 is red on the base, where no `finish_gate` event follows the answer. Then call `finish/3` from the answer path as design D3 says. Verify S1, S2 and the `answer_*_test.exs` suites. Oracle: finishing on any converged answer fails S2; finishing without recording `loop_ended` fails S1's last event. {tier: standard}
  Fault-injection plan: drop the all-ticked test, and S2 records a `finish_gate`; drop the `loop_ended` record, and S1's last event is `closed`.

## 4. A blocked run yields to the tasks it names

- [ ] 4.1 Write `coding-loop/FR-816/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/blocked_yield_test.exs` beside `parked_task_hold_test.exs`; S1 is red on the base, where the change is held and no session starts. Then read the ask in `hold_parked/3` as design D4 says. Verify S1 to S3 and `parked_task_hold_test.exs` (`coding-loop/FR-363/S1` to `S3`). Oracle: lifting the hold for any `blocked:` ask starts a session in S3; lifting it without answering the waiting run leaves 3.2 waiting in S2. {tier: standard}
  Fault-injection plan: lift the hold for every `blocked:` ask, and S3 starts a session; skip the answer, and S2 finds 3.2 still waiting.

## 5. Gates

- [ ] 5.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate tick-only-moved-tasks-and-finish-answered-changes --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic} {tier: standard}
