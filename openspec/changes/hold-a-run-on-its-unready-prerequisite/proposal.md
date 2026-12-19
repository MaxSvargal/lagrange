## Why

Measured on RESHER 2026-12-18 (orchestrator, lane lgdepwait-1219): 41% of 234 coder turns made no edit. Their stop notes name a prerequisite that is not on the branch: 22-enter-opening-balances 6.1 resumed five times ("None of 6.1's dependencies has landed, so I made no code change"), 153 4.3 three times ("Task 4.1 is still not on the branch"), 152 3.6 ("183 task 3.10 is still open"), 175 5.2 and 6.2 ("5.1 is still open on this branch"). A stop without a `blocked` object parks with an ask (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:5907`), the ask is answered with "make no edit and end the turn" and the run resumes; each resume takes a slot, a base merge, a prepared seat and a session, and edits nothing.

## Evidence

- The orchestrator's RESHER count of 2026-12-18 (lane brief lgdepwait-1219): 41% of 234 coder turns made no edit; the stop notes quoted above.
- `packages/lagrange_loop/lib/lagrange/loop/runner.ex:5907`: a stop note without `blocked` parks with the ask "blocked: task ID: NOT_DONE".
- `packages/lagrange_loop/lib/lagrange/loop/steward/ask_rules.ex:82`: the rule `waits_on_task` answers an open prerequisite with "make no edit and end the turn", which resumes the run.
- `packages/lagrange_loop/lib/lagrange/loop/store/task_run.ex:67`: the action `:hold` kept the ask of an earlier park, so a run held after an answer was not read as held (`Blocked.held/1` reads only runs with no ask).

## What Changes

- **`coding-loop/FR-10294`: the closing note takes a `waits_on` field (a task id, `CHANGE#ID` or a change name); a stop that sets it holds the run on that prerequisite as a `blocked` wait does (`coding-loop/FR-779`), with no ask, until the task is ticked on the base or the change landed.**
- **`coding-loop/FR-10295`: a stop with no edit on the same base content as the task's last stop with no edit holds the run until the base changes in the files the task names.**
- **`coding-loop/FR-10296`: `status` lists the held runs under one line per prerequisite with their count.**
- **`coding-loop/FR-10297`: each vitals window records the coder turns and the no-edit turns of its hour, `mix lagrange.loop metrics --no-edit` prints them per hour, and the vitals pass keeps one orchestrator item open while more than 25% of the coder turns of the last 2 h made no edit.**

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: coding-loop/FR-10294, coding-loop/FR-10295, coding-loop/FR-10296, coding-loop/FR-10297 (added).

## Non-Goals

- Starting a task only when its prerequisites are on the base: `wait-for-a-prerequisite-on-the-base-without-a-turn` (`coding-loop/FR-713`, `coding-loop/FR-714`) owns the picker; this change covers a run that already started and stops on a prerequisite.
- The steward's `waits_on_task` answer and the settle pass's classes stay as they are; a run that resumes on them and stops twice with no edit is held by `coding-loop/FR-10295`.

## Metric

- No-edit share of coder turns on RESHER: 41% of 234 on 2026-12-18; target under 25% per 2 h (the item of `coding-loop/FR-10297`).

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/blocked.ex`, `runner.ex`, `prompt.ex`, `vitals.ex`, `commands.ex`, `store/task_run.ex` (the action `:hold` clears a stale ask), `lib/mix/tasks/lagrange.loop.ex`.
