## Why

`Gatehouse.OpenSpec.Tasks.line/1` (`packages/gatehouse_openspec/lib/gatehouse/open_spec/tasks.ex:29`) is the public reader of a `tasks.md` line, and `Lagrange.Loop.Tasks` already reads through it (`packages/lagrange_loop/lib/lagrange/loop/tasks.ex:11`). Three other modules of `lagrange_loop` read the same lines with a regex of their own, and none of them knows the `- [~]` in-progress box:

| Module | Regex | `- [~]` | Effect |
|---|---|---|---|
| `packages/lagrange_loop/lib/lagrange/loop/settle.ex:25` | `^\s*- \[( \|x\|X)\] (\d+(?:\.\d+)+)\b` | not a task | `classify/4` closes the run's ask as stale: "task N is no longer a task of C" (`settle.ex:96`) |
| `packages/lagrange_loop/lib/lagrange/loop/steward/ask_rules.ex:19` | the same, without the text | not a task | `waits_on_task` leaves an in-progress earlier task out of `open` and may answer "ticked on main: merge main and go on" (`ask_rules.ex:76`) |
| `packages/lagrange_loop/lib/lagrange/loop/blocked.ex:182` | `^- \[x\] ` and `^- \[ \] ` at column 0 | ignored | `landed?/3` reads a change whose only open tasks are `- [~]` or indented as landed |

`read-every-task-line-through-one-parser` (approved) moves the four regexes of `gatehouse_openspec` onto the reader; it names no module of `lagrange_loop`, so these three stay.

## Evidence

- MEASURED 2026-11-30 on Lagrange `main` b3c609038b: the three regexes above, read in place; `git grep -F -- '- [~]'` over `openspec/changes/*/tasks.md` finds the box in one change today, so the defect is latent: it fires the first time an agent marks a task in progress on the base while an ask of that task is open.
- 2026-11-30, review of `settle-process-asks-in-the-runner` for its retro-approval (lane `settledone-1130`): `Settle.classify/4` was the first place found; the other two came from a grep for the same pattern.

## What Changes

- `Settle`, `Steward.AskRules` and `Blocked` read task lines through `Gatehouse.OpenSpec.Tasks.line/1`, and an in-progress task counts as open in each (`coding-loop/FR-2045`).
- A source rule refuses a new task-line regex in `packages/lagrange_loop/lib` (`coding-loop/FR-2045`).

## Non-Goals

- Changing what the archive check or the task ledger count; `read-every-task-line-through-one-parser` owns `gatehouse_openspec`.
- New box kinds.

## Impact

`packages/lagrange_loop` (`settle.ex`, `steward/ask_rules.ex`, `blocked.ex`); a source rule in `.gatehouse.exs`.

## Consumers

- Lagrange's own loop host: an ask on a task marked `- [~]` on the base stays open instead of being closed as stale (`packages/lagrange_loop/lib/lagrange/loop/settle.ex`).
  Cost: none per pass beyond today's reads.
  Escape hatch: none needed; the change only makes in-progress tasks count as open.
- RESHER's loop host: the same reading of RESHER's `tasks.md` (`packages/lagrange_loop/lib/lagrange/loop/steward/ask_rules.ex`).
  Cost: the same.
  Escape hatch: the same.
