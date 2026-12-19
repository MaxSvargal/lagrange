## Why

The owner, 2026-12-19: do not wait for checks; move such tasks out and archive. A change whose remaining open tasks only wait (on a measurement, a check, a reconciliation, a live source, another draft or an owner scope cut) stays unarchived and holds its dependents for days: in a product, `{later: ...}` tasks held its changes 17, 18, 19 and 20, the roots of more than 40 changes. `{later: REASON}` (`verification/FR-9167`) already lets such a change count as finished for its dependents, but the archived change keeps the task with its box open (`packages/gatehouse_openspec/lib/gatehouse/open_spec/archive_ready.ex:160`), so the work has no owner after the archive, and nothing says where it goes.

## Evidence

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/archive_ready.ex` on c189146d92: a deferred task is not counted open, and the archived change keeps it with its box open.
- `openspec/changes/never-hold-development-on-anything-but-precommit/tasks.md` on c189146d92: tasks 2.1 to 2.5, `{later:}` tags that name no owner.

## What Changes

- **A later tag names its target (`verification/FR-10632`).** `{later: TARGET REASON}`: TARGET, the marker's first word, is an open change or a file of the repository; the rest is the reason. The status check refuses an open task whose later tag names neither, or names its own change. The open later tags of the tree get a target: `docs/agents/measurements.md` for a measurement, `replace-prepush-with-an-async-mix-check` where a change owns the work, else the new `docs/agents/later.md`.
- **The archive moves later tasks to their targets (`verification/FR-10633`).** When every open task of a change is a later task, `Gatehouse.OpenSpec.Archive.run/3` first appends each one to its target (a change gets a new numbered group `Moved from CHANGE`, a doc a `## Moved from CHANGE` section) and ticks its line with `{no-behavior: moved to TARGET}`, so the loop's finish step archives the change in the same run, with no park and no wait. A refused archive puts every file back.
- A dependency whose open tasks are only later tasks is already met (`verification/FR-9167/S1`); the planner needs no change.
- The coder's system prompt, the `missing_machine` send-back (`coding-loop/FR-2636`), the lane protocol and the orchestrator's holds reference name the target.

## Impact

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/later.ex` (new), `archive.ex`, `status.ex`.
- `packages/lagrange_loop/lib/lagrange/loop/prompt.ex`, `blocked.ex`, their golden and recorded requests.
- Twelve open changes' `tasks.md` (a target before each reason), `docs/agents/later.md`.
