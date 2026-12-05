## Why

When every task of a change is ticked, the runner asks
`Gatehouse.OpenSpec.ArchiveReady.reasons/3` whether it can be archived and
parks on any reason (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1043`,
`arrived/3`). A ticked task without its `Fault-injection:` or `Caught-by:`
line is one of those reasons
(`packages/gatehouse_openspec/lib/gatehouse/open_spec/task_ledger.ex:220`),
and the coder can write it, yet the run parks for a person. A red finish
gate whose every step is the agent's gets a repair turn
(`coding-loop/FR-641`, `packages/lagrange_loop/lib/lagrange/loop/runner.ex:937`); this refusal does not. On
2026-12-04 a loop parked a finished change on exactly that, and 37
approved changes on main have every task ticked (`## Evidence`).

## What Changes

- **An archive refusal whose every reason is a task record gets a repair
  turn (`coding-loop/FR-1989`).** When `ArchiveReady` refuses a change
  whose tasks are all ticked, and every reason is one the coder owns (a
  ticked task without a required note, a note not shaped
  `<path> -- <what>`, a `{no-behavior:}` marker without a reason), the
  runner gives the coder a repair turn naming each task and the missing
  line, up to the config's `repairs`, and asks again. A reason the coder
  does not own (an undecided SCR, an invalid delta, a path reference), or
  spent repairs, parks as today, naming every reason.

## Non-Goals

- What a task record must hold: `verification/FR-1074` and the
  `tick_requires` setting.
- Changing `ArchiveReady`'s answer to `mix gatehouse.openspec.archive_ready`:
  the task prints the same reasons.
- A finished change taken by an archive run without a coder
  (`keep-claims-and-runs-in-step-with-main`): it parks as that change says.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-1989`.

## Impact

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/archive_ready.ex`:
  `reasons/3` takes `owners: true` and returns each reason with its owner.
- `packages/lagrange_loop/lib/lagrange/loop/runner.ex`: `arrived/3` gives
  an agent-owned refusal a repair turn through `Finish.repair_task/4`.
- `packages/lagrange_loop/lib/lagrange/loop/finish.ex`: the
  `:archive_ready` kind of the repair task's text.

## Metric

`finished_changes_parked_on_task_records`: `finish_parked` rows with key
`archive_ready` whose every reason is a task record, per week on 217.
One on 2026-12-04; target 0.

## Evidence

Dated 2026-12-04.

| What | Where |
|---|---|
| A finished change parked on task records | loop acc0b5bc on 217, change `hand-each-coder-task-its-context-pack`, exit 10 `waiting`, `finish_parked` reason "every task is ticked, but the change cannot be archived: tasks.md: task 1.1 is ticked without a `Fault-injection:` line; ...", tasks 1.1 and 2.1 |
| The park | `packages/lagrange_loop/lib/lagrange/loop/runner.ex:1043` to `:1064` (`arrived/3`) |
| The reason text | `task_ledger.ex:220` (`TaskLedger.unnoted/3`) |
| The repair turn it does not get | `packages/lagrange_loop/lib/lagrange/loop/runner.ex:937` (`finish_red/5`, `coding-loop/FR-641`) |
| Required notes | `./.gatehouse.exs:489` (`tick_requires: ["Fault-injection:", "Caught-by:"]`) |
| Changes that can reach this path | 37 approved changes on main with every task ticked (36 at dad52d639b) |
