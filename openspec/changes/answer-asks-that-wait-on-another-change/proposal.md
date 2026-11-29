## Why

The owner directed on 2026-11-28 (translated): "Analyse the loop agents' work, fix all errors, resolve all problems, automate the processes."

The change `let-the-steward-answer-the-common-asks` (lane `lane/lgautonomy-1128`, tip 97a586703, not yet on main) gives the steward five ask rules: `base_conflict`, `waits_on_task`, `harness_fixed`, `overflow` and the closing `no_answer`. Its own Evidence says the asks are mostly base conflicts, waits on an earlier task, harness faults, dead asks and overflows. One more common kind is left to the orchestrator by hand: an ask whose run waits on another change landing ("blocked: depends on CHANGE, not yet on main"). `waits_on_task` reads only an earlier task of the same change, so a wait on another change falls through every rule, is escalated once and then skipped as done. The run then stays parked until the orchestrator reads the ask, answers "hold" and later remembers to resume it when the change lands.

The landing is already an event the loop records: a `landed` run event (`packages/lagrange_loop/lib/lagrange/loop/train.ex:35`, `packages/lagrange_loop/lib/lagrange/loop/staging.ex:243`) and the archive on main.

## What Changes

- **A `waits_on_change` rule (`coding-loop/FR-1879`).** A rule entry `limits: [rule: "waits_on_change"]` answers an open ask whose text names another change as the blocker with "hold until CHANGE lands; make no edit and end the turn", ending with `(steward rule waits_on_change)`, in the terms of the other rules of `let-the-steward-answer-the-common-asks`. The rule skips (records nothing) when the named change is already archived or landed on main, or does not exist.
- **The steward resumes the run on the landing (`coding-loop/FR-1879`).** The answer records a `waits_on_change` row in the steward state. The pass that sees the change landed on main (its archive, or a `landed` event naming it) delivers the second answer "CHANGE landed: merge main and go on" on the same run, and clears the row. The resume is capped like the other rules: the rule entry's `per_run` and the policy's `answers_per_day`, and a hold older than a cap (default 7 days) escalates once as `stale_hold` instead of waiting forever.
- **Each step leaves an audit row (`coding-loop/FR-1880`).** The hold, the resume and the stale escalation are rows in the steward's digest with the run, the change and the ask id, as the other rules' answers are.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-1879`, `coding-loop/FR-1880` (added); they extend the rule family of `coding-loop/FR-1653` (in the open change) and must land after it.

## Non-Goals

- A wait on an earlier task of the same change (`waits_on_task`).
- Raising a plan item on an event (`coding-loop/FR-910`): that starts a plan entry, this answers a parked run's ask.
- Answering with a model: the rule reads the ask text, the stream and main only.

## Metric

- Parked runs waiting on a landing of another change that a person answered and resumed by hand: counted from the answer files of `lginbox2-1128` and `rsinbox2-1128` when the first rule pass runs; target 0 by hand.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/steward/ask_rules.ex` (from the open change): one rule and its resume pass.
- `packages/lagrange_loop/lib/lagrange/loop/steward.ex`: the resume step each pass.
- A new test file `packages/lagrange_loop/test/lagrange/loop/steward_waits_on_change_test.exs`.
