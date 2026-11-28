## Context

A person task is a task line carrying `{person: person/<file>}`; the file
is an action (`.md`, manifest `Recommended:`, `Blast-radius:`,
`Command:`) or a patch (`.patch`, `.diff`), and its manifest is the
lines before the first blank line
(`packages/gatehouse_openspec/lib/gatehouse/open_spec/person_files.ex:86-111`,
`:159-178`). The loop's picker skips such a task with the reason
"attended" (`packages/lagrange_loop/lib/lagrange/loop/tasks.ex:112-113`);
the runner records the skip and holds the change `waiting`
(`packages/lagrange_loop/lib/lagrange/loop/runner.ex:436-440`, `:353-359`).
`Gatehouse.OpenSpec.Approve.approve/3` with `check: true` decides for any
actor and writes nothing; it passes a change whose status is `draft`,
`approved` or `in-progress` (with `reapprove:`) that validates, passes the
status check and has a contract to move or one already in place
(`packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex:73-78`,
`:151-176`). The task commit shape allows only `Test-Rewrite:` and
`Co-Authored-By:` after `Change:` and `Task:`
(`packages/gatehouse_openspec/lib/gatehouse/open_spec/task_commit.ex:33`,
`:172-188`).

## Goals / Non-Goals

**Goals:** a person task whose only act an approved contract already
shows done is ticked with no person and no model, in a commit that names
the rule; a task with any other content is never ticked by it.

**Non-Goals:** reading task prose; a new approval path; person tasks
outside the two shapes.

## Decisions

- **D1. The manifest is the content, not the prose.** The rule reads the
  task's markers and the person file's manifest. The queue already takes
  the command from `Command:` and never from backticks in a task's text,
  because a task's text often quotes commands it does not ask for
  (`list-the-persons-decisions-from-the-repository`, design). The
  `{no-behavior: <reason>}` marker is the drafter's statement that the
  task holds no logic; without it the rule does not tick, so a tick never
  needs the `Fault-injection:` and `Caught-by:` notes of
  `verification/FR-1074`. *Alternative:* a new `Met-by:` manifest key.
  Rejected: the two shapes are already decidable from what person files
  carry.
- **D2. Two shapes, both decided by existing checks.** An approve action
  is met when the change is past `draft`, has no proposed contract left,
  and `Approve.approve(root, names, check: true, by: :person)` (with
  `reapprove: true` for an in-progress change) approves every name. A
  contract patch is met when `git apply --reverse --check` passes, the
  same test `PersonQueue` uses for a done patch, and the same check run
  approves the change. A `draft` change fails D2 on purpose: its approval
  is still the person's act.
- **D3. One parser for the command.** `Command:` is split on whitespace
  and must start `mix gatehouse.openspec.approve`; its arguments are read
  with the mix task's own `OptionParser` switches. Any token that is not
  a change name or a known switch, and any of `&&`, `;`, `|`, `||` or a
  newline, disqualifies. `--check` in the command is allowed and changes
  nothing.
- **D4. The rule's trailers come from the rule only.** `TaskCommit`
  gains an internal entry that takes `Ticked-By: rule` and
  `Tick-Rule: verification/FR-1368` from `MetPersonTasks`; the public
  `--trailer` list stays `Test-Rewrite` and `Co-Authored-By`, so an agent
  cannot claim the rule for a task it ticked itself.
- **D5. The runner ticks in its lane.** `Runner.pick/2` hands the
  attended skips to the rule before `skip/2`; each met task is ticked
  with `Tasks.tick/3`, staged and committed with the rule's commit under
  `GATEHOUSE_ACTOR=runner`, so the commit hook runs as for any task
  commit. The tick reaches the base with the lane's landing, as every
  task commit does. *Alternative:* a steward verb that commits on the
  base. Rejected: the steward has no worktree of the change and its own
  commit on the base would bypass the landing queue.

## Risks / Trade-offs

- [A drafter marks a real person step `{no-behavior:}` with an approve
  command] -> the rule ticks only when the approval itself already
  happened, so the tick states a fact the repository holds; the person
  still sees the commit and its trailer.
- [`approve --check` is slow on a large tree] -> it loads the tree once
  per call; the runner calls it only for attended tasks with a
  qualifying shape, at most once per change per run.

## Migration Plan

No data change. Existing person tasks of the two shapes are ticked by the
first run of their change after the change lands; task 3.1 counts them
first. Rollback: revert; ticks already landed stay, each with its trailer.

## Open Questions

None.

## Reuse record

- `Gatehouse.OpenSpec.PersonFiles` (`tasks/1`, `marked/1`, `kind/1`,
  `manifest/2`) for the markers and the manifest.
- `Gatehouse.OpenSpec.Approve.approve/3` with `check: true` for D2.
- `git apply --reverse --check`, as `Gatehouse.OpenSpec.PersonQueue`
  runs it for a done patch.
- `Gatehouse.OpenSpec.TaskCommit` for the commit shape;
  `Lagrange.Loop.Tasks.tick/3` for the tick.
- Considered and not used: `Gatehouse.OpenSpec.Status.waiting/1`, which
  reads `{operator:}` markers only; the steward's `approve` verb, which
  approves drafts and commits nothing in a lane.

## Forward review

### Related changes

- `approve-small-work-by-a-standing-rule`: approves drafts by a rule;
  this change never approves, it reads an approval that happened.
- `list-the-persons-decisions-from-the-repository` and
  `queue-every-persons-decision-in-one-place`: the queue drops a done
  patch; with this change its task is also ticked.
- `run-person-steps-from-a-runbook`: runs person steps a person starts;
  unrelated to ticking.

### Options

Two-way door: one library, one command, one runner call.

### Load and time budget

One `approve --check` per qualifying task per run; seconds.

### Complexity

Linear in the open tasks of the run's changes.

### Resource bounds

At most one commit per change per run.

### Recursion and re-entry

None. A ticked task is no longer open, so a second run finds nothing.

### Failure and degraded mode

A check that errors leaves the task open and skipped, as today, and the
skip's reason names the error.

### Security and tenancy

No credential. The rule cannot approve; the trailers cannot be passed by
an agent.

### Public interface

`mix gatehouse.openspec.tick_met`; the trailers `Ticked-By:` and
`Tick-Rule:`; the event `ticked_by_rule`.

### Observability

The `ticked_by_rule` event; `git log --grep 'Tick-Rule:'`.

### Second and third step

Further shapes (an SCR answered with a `Decision:` line, a `Done:` line
in an action file) can join the rule one at a time, each with its own
scenario.

### Grounding

`packages/gatehouse_openspec/lib/gatehouse/open_spec/person_files.ex`,
`packages/gatehouse_openspec/lib/gatehouse/open_spec/person_queue.ex:180-198`,
`packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex:66-176`,
`packages/gatehouse_openspec/lib/gatehouse/open_spec/task_commit.ex`,
`packages/lagrange_loop/lib/lagrange/loop/tasks.ex:65-113`,
`packages/lagrange_loop/lib/lagrange/loop/runner.ex:289-359`.
