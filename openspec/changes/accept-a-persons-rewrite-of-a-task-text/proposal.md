## Why

`task_ledger` blocks a task text rewrite that a person committed on a lane. On
2026-11-25 the person commit `6d949728e` accepted SCR-002 of
`fix-seven-loop-and-lane-gaps-found-on-1116` and rewrote task 2.2 in
`openspec/changes/fix-seven-loop-and-lane-gaps-found-on-1116/tasks.md`, with the trailer
`Approved-By: person`. Lane `gapfix2-1125` inherited it from `lane/gapfix-1125`
and its gate reported: `change fix-seven-loop-and-lane-gaps-found-on-1116 changed the text
of task 2.2 since main` (`task_ledger: blocked`; the `## Evidence` section of
the design has the lines). The exemption of `verification/FR-1135` did not
apply because for an agent it reads an SCR only as the base holds it
(`packages/gatehouse_openspec/lib/gatehouse/open_spec/scr.ex:43`), and the
acceptance came in on the lane, not on `main`. The step's own message says
"a person commits a deliberate rewrite", but the step cannot see that a person
did (`packages/gatehouse_openspec/lib/gatehouse/open_spec/task_ledger.ex:184`).
Gatehouse already recognizes such a commit for ceilings and for a person's
file edits: `Gatehouse.Base.person_commit/3`
(`packages/gatehouse/lib/gatehouse/base.ex:423`).

## What Changes

- **A person's commit sanctions its own rewrite** (`verification/FR-1423`).
  `task_ledger` accepts a changed task text when the last commit between the
  base and `HEAD` that touched that `tasks.md` has one parent, the full person
  trailer set of `verification/FR-1302` (`Approved-By: person`,
  `Approval-Rule: by-name` and a non-empty `Person:`) and a `Change:` trailer
  naming that change, and the task's text in the working tree equals its text
  in that commit. A commit with only `Approved-By: person` and `Change:` is
  read as an agent edit. A later
  commit that edits the text again is judged as today.
- The step says which commit it accepted, once, on the pass line.

## Non-Goals

- Lost tasks: a person's commit does not sanction deleting a task; the finding
  stays, as for an SCR (`verification/FR-1135`).
- Ticks without their lines, and any other change in the ledger.
- An orchestrator trailer: `Approved-By: orchestrator` is not read here; the
  person's acceptance is the one a rewrite needs.
- Who may write the trailer: as for `Gatehouse.Base.person_commit/3`, trailers
  are all the proof there is and hooks keep an agent from forging them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1423`.

## Impact

`packages/gatehouse_openspec`: `Gatehouse.OpenSpec.TaskLedger` (the sanction
test) and `Gatehouse.OpenSpec.Scr`'s sibling reading; `packages/gatehouse`:
`Gatehouse.Base` (a commit reader that returns the trailer set of the last
commit touching a path).

## Consumers

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/task_ledger.ex`: every lane
  that inherits a person's rewrite from another lane or carries one of its own.
  - Cost: one `git log` over the base..HEAD range per touched `tasks.md` with a
    changed text, and one `git show` of that file at the commit.
  - Escape hatch: none needed; the exemption applies only to a commit with the
    person's trailers, and a person drops it by committing without them.
- RESHER (`packages/gatehouse_openspec` through its `mix.exs` pin): the same.
  - Cost: the same.
  - Escape hatch: the same.
