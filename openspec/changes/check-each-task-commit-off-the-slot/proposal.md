## Why

The owner's rule (2026-12-04, translated, asked about ten times): "Checks must be fully asynchronous to development ... Checks do not slow down later work in ANY way ... There must be zero idle time between one task and the next."

Today the slot that coded a task waits for that task's check, and before the first task it waits for a check of the base. Measured on 217 over 24 h (review `docs/harvest/async-checks-review-2026-12-04.md`, section 3, W1 and W5):

- The per-task precommit ran 186 times in the slot for 20.3 h: green median 370 s, p90 901 s; red median 617 s, p90 1,901 s (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2888` `checked/7`, `packages/lagrange_loop/lib/lagrange/loop/runner.ex:2450` `run_check/2`).
- The start check ran 61 times for 17,057 s, up to 760 s (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2058`, `packages/lagrange_loop/lib/lagrange/loop/runner.ex:2313` `start_check/2`).
- Coder turns took 18.5 h of the 144 slot-hours (12.8%); checks held a slot for 36.7 h.
- In loop `dc460ede` the slot coded 4,060 s and waited 6,939 s; four tasks were held behind a red check and never ran.

## What Changes

- **A task ends at its commit (`coding-loop/FR-2026`).** After the coder's turn and the lint of `lint-the-task-record-before-the-commit`, the loop commits the task, pushes the loop branch to the mirror, records `closed`, and starts the next open task in the same slot. The task's check runs against that commit on check capacity, outside the slot, and records its verdict on the task commit.
- **A red verdict becomes a fix task (`coding-loop/FR-2027`).** A red verdict on task commit C adds a fix task at the head of C's change with C's findings; the next turn of that change takes it. Two red fixes revert C on the loop branch with a commit and reopen the task. Other changes never wait. A harness red is rerun on check capacity and parks nothing; an ask on a task commit closes when a later commit of the change is green (on 2026-12-04 harness:network asks stayed open after `dc460ede` went green at 10:54 and `1a95cf0b` at 10:04).
- **No start check in a slot (`coding-loop/FR-2028`).** The loop no longer checks the base tree before its first task; the base's verdict is the train's.
- `coding-loop/FR-003` is modified: the check grades the task commit off the slot, and its findings reach the coder as a fix task.

## Supersedes

- The in-slot check after each turn of `coding-loop/FR-003`, and the same-session repair of `coding-loop/FR-004` for a check that has not answered by the next turn. `coding-loop/FR-004` keeps its rounds and restart for the fix task.
- `park-a-loop-while-its-gate-runs` (approved, 0/12): it gives the slot back only for long or remote gates; here no gate holds the slot. An SCR on it after approval.
- `keep-coding-while-the-train-proves` (approved, 0/8): its design.md keeps the per-task check synchronous. An SCR on it after approval.

## Non-Goals

- The finish gate and the hand-off to the train: `keep-development-independent-of-checks` (`coding-loop/FR-2030`). A red on the train: `keep-checks-from-holding-anyone` (`coding-loop/FR-2024`).
- Where checks run and at what priority: `build-and-test-only-on-the-check-host`, `run-checks-below-coders-on-the-loop-host`.
- The gates' steps.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2026`, `coding-loop/FR-2027` and `coding-loop/FR-2028` added, `coding-loop/FR-003` modified.

## Consumers

- The Lagrange and Axonn loops on 217 (`loop@217.194.148.240`), and any loop host running `mix lagrange.loop`.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Runner` (`checked/7`, `ticked_check/4`, `run_check/2`, `start_check/2`, `run_tasks/3`), a new verdict reader for task commits, `Lagrange.Loop.Config`.
- Status and events: a `task_verdict` event per task commit.
