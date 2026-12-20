## 1. Hold a run on its unready prerequisite (`coding-loop/FR-10294` to `coding-loop/FR-10297`)

- [x] 1.1 Read `waits_on` as a wait in `Blocked.read/1`, add it to the note schema in `Prompt` and to the recorded requests in `test/fixtures/turn_requests/` (`coding-loop/FR-10294/S1`, `coding-loop/FR-10294/S2`). Verify: `mix test test/lagrange/loop/hold_a_run_on_its_unready_prerequisite_test.exs test/lagrange/loop/turn_requests_test.exs` in `packages/lagrange_loop`. {tier: standard} {tokens: 40000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/blocked.ex:385 -- `lifted?/4` of an `after:` hold answers true on an unchanged base
  Caught-by: packages/lagrange_loop/test/lagrange/loop/hold_a_run_on_its_unready_prerequisite_test.exs:47 -- the rerun on the unchanged base sent a turn
- [x] 1.2 Hold a second stop with no edit on unchanged base content on `base:DIGEST PATH...` in `Runner`, and clear a stale ask in the `TaskRun` action `:hold` (`coding-loop/FR-10295/S1`). Verify: `mix test test/lagrange/loop/hold_a_run_on_its_unready_prerequisite_test.exs` in `packages/lagrange_loop`. {tier: standard} {tokens: 40000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex:6369 -- the repeat stop parks on an ask instead of holding
  Caught-by: packages/lagrange_loop/test/lagrange/loop/hold_a_run_on_its_unready_prerequisite_test.exs:81 -- the repeat stop opened an ask instead of the `base:` hold
- [x] 1.3 Print the held runs one line per prerequisite with their count in `Blocked.lines/1`, and update the two status assertions of `test/lagrange/loop/blocked_kind_test.exs` (`coding-loop/FR-10296/S1`). Verify: `mix test test/lagrange/loop/hold_a_run_on_its_unready_prerequisite_test.exs test/lagrange/loop/blocked_kind_test.exs` in `packages/lagrange_loop`. {tier: standard} {tokens: 20000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/blocked.ex:606 -- one group per held run, so two runs on one prerequisite print two lines
  Caught-by: packages/lagrange_loop/test/lagrange/loop/hold_a_run_on_its_unready_prerequisite_test.exs:111 -- no line `change x landed: 2 held`
- [x] 1.4 Record `no_edit_turns` in each vitals entry, print it with `metrics --no-edit` and keep the orchestrator item `no_edit_turns` past 25% over 2 h (`coding-loop/FR-10297/S1`). Verify: `mix test test/lagrange/loop/hold_a_run_on_its_unready_prerequisite_test.exs test/lagrange/loop/vitals_test.exs` in `packages/lagrange_loop`. {tier: standard} {tokens: 30000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/vitals.ex:289 -- the share threshold multiplied by ten
  Caught-by: packages/lagrange_loop/test/lagrange/loop/hold_a_run_on_its_unready_prerequisite_test.exs:165 -- no item at 2 of 5 turns
