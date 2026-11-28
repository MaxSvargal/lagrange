## Why

A person task waits for a person even when the thing it asks for is
already true. The loop's picker skips every task that carries
`{person: ...}` (`packages/lagrange_loop/lib/lagrange/loop/tasks.ex:112-113`,
`coding-loop/FR-235`), and a change with a skipped task ends `waiting`,
is not finished and holds its dependents. A person task whose only act
is "approve this change" or "apply this patch to the change's
`contract.yaml`" stays open after the change was approved and the
contract moved in, so the orchestrator ticks it by hand, or the change
never archives.

The repository already knows when such a task is met:

- `mix gatehouse.openspec.approve CHANGE --check` decides as the
  approval would, for any actor, and writes nothing
  (`packages/gatehouse_openspec/lib/mix/tasks/gatehouse.openspec.approve.ex:34-37`);
  an `approved` change passes it
  (`packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex:161-164`).
- `Gatehouse.OpenSpec.PersonQueue` already treats a person patch as done
  when `git apply --reverse --check` passes on it, and drops it from the
  person's queue
  (`packages/gatehouse_openspec/lib/gatehouse/open_spec/person_queue.ex:180`,
  `:193-198`), but nothing ticks the task that names it.
- A person file's manifest names its `Command:`
  (`packages/gatehouse_openspec/lib/gatehouse/open_spec/person_files.ex:94-97`);
  the queue reads the command from there and never from the task's
  prose (`list-the-persons-decisions-from-the-repository`, design).

The owner's rule for the loop (standing permission 7, 2026-11-08) is that
a step with fixed rules is done by the platform with no model. Ticking a
met approval task is such a step.

## What Changes

- **A rule names the person tasks an approved contract already meets
  (`verification/FR-1368`).** `Gatehouse.OpenSpec.MetPersonTasks` and
  `mix gatehouse.openspec.tick_met CHANGE... [--commit]` find each open
  task of the named changes that carries exactly one
  `{person: person/<file>}` marker and a `{no-behavior: <reason>}` marker,
  whose person file is one of two shapes, and whose shape is met:
  - an action whose manifest `Command:` is one
    `mix gatehouse.openspec.approve` invocation and nothing else; met
    when every change it names is `approved` or `in-progress`, holds no
    proposed contract waiting to move, and
    `approve NAMES --check` (with `--reapprove` for an in-progress one)
    would approve them all;
  - a patch whose every target is the change's own `contract.yaml` or
    proposed contract; met when the patch is already applied
    (`git apply --reverse --check`) and `approve CHANGE --check` would
    approve the change.

  With `--commit` it ticks those tasks in `tasks.md` and writes one
  commit per change in the task commit shape of `coding-loop/FR-145`,
  with the trailers `Ticked-By: rule` and
  `Tick-Rule: verification/FR-1368`. `--trailer` of
  `mix gatehouse.openspec.task_commit` keeps refusing both trailers, so
  only the rule writes them. Any other task, including a person task
  with a second marker, another command or no `{no-behavior:}`, is left
  open and named with the reason.
- **The runner ticks a met person task instead of skipping it
  (`coding-loop/FR-597`).** Before the picker's skip of
  `coding-loop/FR-235`, the runner applies the rule to the attended
  tasks of its changes in its worktree, commits each met one there as
  above, and records a `ticked_by_rule` event in place of `skipped`. The
  tick lands with the lane. A change whose open tasks were all met person
  tasks then finishes and lands as any change whose tasks are done.

## Non-Goals

- Judging the prose of a task. The rule reads the markers and the person
  file's manifest only; a task whose only content a model would have to
  read stays with the person.
- Approving a change. The rule only reads `approve --check`; approval
  stays with `verification/FR-1008` and its callers.
- Person tasks of any other kind: a host step, a decision on an SCR, a
  measurement on a machine, an edit to a protected path other than the
  change's own contract.
- A steward verb. The runner already works in the change's lane and
  commits its tasks; a separate actor would need its own landing.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `spec-process`: `verification/FR-1368` (added).
- `loop-watch`: `coding-loop/FR-597` (added).

## Metric

- Open person tasks on Lagrange `main` whose shape the rule meets: no
  baseline; task 3.1 counts them with `mix gatehouse.openspec.tick_met`
  over every open change and records the count as `MEASURED <date>`.
  Target 0 one day after the change lands.
- Person tasks ticked by hand in a commit whose trailers name the
  orchestrator, per week: no baseline; read from `git log` by task 3.1.

## Impact

- `gatehouse_openspec`: new `Gatehouse.OpenSpec.MetPersonTasks` and
  `mix gatehouse.openspec.tick_met`; `Gatehouse.OpenSpec.TaskCommit`
  takes the rule's two trailers from that caller only. Reads
  `Gatehouse.OpenSpec.PersonFiles`, `Gatehouse.OpenSpec.Approve` with
  `check: true`, `Gatehouse.OpenSpec.Metadata`.
- `lagrange_loop`: `Lagrange.Loop.Runner` (its `pick/2` and `skip/2`),
  `Lagrange.Loop.Tasks.tick/3`, one new event kind.
