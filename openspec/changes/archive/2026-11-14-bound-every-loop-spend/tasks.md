## 1. The base a loop diffs against

- [x] 1.1 Write `coding-loop/FR-290/S1` first in `packages/lagrange_loop/test/lagrange/loop/fork_point_test.exs`; red while the plan check diffs against a local base branch older than the worktree. Then diff against the worktree's fork point from the start point in `Runner` by D0. Verify S1, `plan_test.exs`, `handoff_test.exs` and `finish_test.exs`. {tokens: 30000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- the check, handoff and finish diff against the base name (the code before this task)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/fork_point_test.exs -- a plan worktree cut from a start point newer than the local base finds only its own paths

## 2. Plan runs that did not land

- [x] 2.1 Write `coding-loop/FR-281/S1` and `coding-loop/FR-281/S2` first in `packages/lagrange_loop/test/lagrange/loop/unlanded_plan_test.exs`; red while the tick plans a change whose plan run stalled. Then replace `Watch.parked/1` with `Watch.unlanded/2` and record the start commit in `Runner.start/7` by design D1. Verify S1, S2, `parked_plan_test.exs`, `plan_approval_test.exs` and `watch_test.exs` with `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test`. {tokens: 40000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- decide/2 sets aside only plan runs that wait (the code before this task)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/unlanded_plan_test.exs -- a stalled plan run is not planned again on the same change text
- [x] 2.2 Write `coding-loop/FR-281/S3` first in the same file; red while a faulted resume fails the run. Then retry the first turn once in a new session by D2. Verify S3 and `plan_test.exs`. {tokens: 30000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- attempt/4 fails a faulted resume without an answer (the code before this task)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/unlanded_plan_test.exs -- a replan whose resumed session is gone goes on in a new session

## 3. The stream window and the change's spend

- [x] 3.1 Write `coding-loop/FR-282/S1` first in `packages/lagrange_loop/test/lagrange/loop/spend_test.exs`; red while the window dedupes by change and task. Then key the window by task run in `StreamCost` by D3. Verify S1 and `stream_cost_test.exs`. {tokens: 25000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/stream_cost.ex -- tasks/3 keeps one entry per change and task (the code before this task)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/spend_test.exs -- ten parks of one task in ten runs hold the change's stream
- [x] 3.2 Write `coding-loop/FR-282/S2` first in the same file; red while a change over its spend starts. Then add `Lagrange.Loop.Spend`, the `change_spend` key, the watch and turn checks and `resume --change` by D3. Verify S2 and `watch_test.exs`. {tokens: 45000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- attempt/4 starts a turn whatever the change spent (the code before this task)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/spend_test.exs -- a change over its spend is held, alerted once, not started and parked before a turn

## 4. The overflow answer

- [x] 4.1 Write `coding-loop/FR-283/S1` first in `packages/lagrange_loop/test/lagrange/loop/overflow_answer_test.exs`; red while the answer resumes the overflowed session. Then build the continue prompt in `answer_prompt` by D4. Verify S1, `answer_test.exs` and `soft_limit_test.exs`. {tokens: 25000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- answer_prompt resumes run.session_id for an overflow ask (the code before this task)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/overflow_answer_test.exs -- continue after an overflow resumes no session

## 5. The reviewer's turn

- [x] 5.1 Write `coding-loop/FR-284/S1` and `coding-loop/FR-284/S2` first in `packages/lagrange_loop/test/lagrange/loop/reviewer_turn_test.exs`; red while the reviewer asks again after an error and records no turn. Then apply D5 in `Reviewer`, `Runner.review/3` and `PlanRun.judge/6`. Verify S1, S2, `finish_test.exs` and `plan_approval_test.exs`. {tokens: 35000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/reviewer.ex -- ask/4 runs with no budget or slot and retries an error (the code before this task)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/reviewer_turn_test.exs -- a reviewer turn runs once under the budget and the slot and is recorded

## 6. The session's total

- [x] 6.1 Write `coding-loop/FR-285/S1` first in `packages/lagrange_loop/test/lagrange/loop/session_spend_test.exs`; red while a turn's calls sum past the cap. Then count the session's calls in `on_call`, add `session_spend` and treat the halt as blocked by D6. Verify S1 and `prompt_budget_test.exs`. {tokens: 25000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- on_call reads one call's context (the code before this task)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/session_spend_test.exs -- a session over its total halts and parks blocked

## 7. The same ask

- [x] 7.1 Write `coding-loop/FR-286/S1` and `coding-loop/FR-286/S2` first in `packages/lagrange_loop/test/lagrange/loop/same_ask_test.exs`; red while three runs on one ask open no alert and each limit fault opens an item. Then apply D7 in `Watch.tick/2` and `Runner.limit_notify`. Verify S1, S2 and `subscription_limit_test.exs`. {tokens: 30000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- tick/2 does not group waiting runs (the code before this task)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/same_ask_test.exs -- three runs on one ask alert once and hold the change

## 8. The session across a restart

- [x] 8.1 Write `coding-loop/FR-287/S1` first in `packages/lagrange_loop/test/lagrange/loop/restart_session_test.exs`; red while the restarted loop opens a new session. Then add `TaskRun` `:note_session` and resume it in `start_task/3` by D8. Verify S1 and `watch_test.exs`. {tokens: 30000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- start_task/3 picks the session without the running run's (the code before this task)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/restart_session_test.exs -- exit 75 after a turn resumes the session

## 9. One rehearsal per tree

- [x] 9.1 Write `coding-loop/FR-288/S1` first in `packages/lagrange_loop/test/lagrange/loop/rehearse_once_test.exs`; red while the finish rehearses again. Then add `Rehearsal.current?/2` and use it in `graded/4` by D9. Verify S1 and `finish_rehearsal_test.exs`. {tokens: 25000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- graded/4 rehearses whenever the gate asks (the code before this task)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/rehearse_once_test.exs -- a recorded rehearsal of the current tree runs no turn

## 10. A task whose check already passes

- [x] 10.1 Write `coding-loop/FR-289/S1` first in `packages/lagrange_loop/test/lagrange/loop/passing_start_test.exs`; red while the first prompt does not say the check passes. Then state it in `Prompt.first/1` and `Prompt.next/1` by D10. Verify S1 and `coder_prompt_test.exs`. {tokens: 15000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/prompt.ex -- first/1 says nothing when the start check passes (the code before this task)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/passing_start_test.exs -- a passing start check is named in the first prompt

## 11. Gates

- [x] 11.1 Run `mix precommit`, `mix openspec.check` and `openspec validate bound-every-loop-spend --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 10000}
