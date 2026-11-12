## Why

A task that joins a warm coder session costs a fraction of a task that
starts its own, yet batches rarely form. MEASURED 2026-11-13 on the dev
server loop (`mix lagrange.loop status`): 13 one-task coder sessions
spent about 3.88M tokens and 1.47M ramp-up tokens per closed task, with
a first-pass share of 62%; 3 multi-task sessions spent about 275k tokens
and 155k ramp-up per closed task, first pass 86%. Cache reads are about
97% of all tokens, so the cost of a cold session is mostly the context it
reads again. The join test of `coding-loop/FR-051` asks for a shared
path or a subset of the batch's apps, the runner never reorders tasks to
grow a batch, and the watch puts changes in one line only when their app
sets are equal (`coding-loop/FR-038`). Tasks in one directory, or changes
in overlapping packages, therefore run cold one after another.

## What Changes

- A loop setting `loop: [batch_rule:]`, `:affinity` (the default) or
  `:overlap` (the rule of `coding-loop/FR-051` as it is today).
- Under `:affinity` a task joins the open batch when the overlap test
  holds or when its affinity to the batch reaches `loop:
  [batch_affinity:]` (default 0.2). The affinity is a Jaccard index over
  the apps and the directory prefixes of the two write sets
  (`coding-loop/FR-347`).
- Under `:affinity` the runner picks the next task of a change by a
  topological sort of its tasks: among the ready tasks, the one with the
  highest affinity to the open batch, never before a task it depends on.
  A task depends on the earlier tasks its `{after: ...}` marker names, on
  the earlier tasks it shares a path with, and on every earlier task with
  an empty write set and the reverse (`coding-loop/FR-348`). The dry-run
  plan prints the same order.
- The watch puts changes in one line when the Jaccard index of their app
  sets reaches `loop: [line_affinity:]` (default 0.5), not only when the
  sets are equal; dependents join under the same test. `line_affinity:
  1.0` is today's rule (`coding-loop/FR-349`).
- `loop: [batch_rotate: :rule]` alternates coder sessions between an
  `overlap` and an `affinity` arm. `status` prints per arm the sessions,
  the tokens, the ramp-up and the first-pass share per closed task, and
  names the removal rule "affinity batching does not pay", with the
  setting that restores the old rule, once each arm has 6 sessions and 10
  closed tasks and the affinity arm is worse (`coding-loop/FR-350`).

## Overlap with other changes

- `rotate-the-batch-size-between-coder-sessions` (archived 2026-11-12,
  `coding-loop/FR-254`) built the arm machinery: a session ordinal, an
  `arm` on the `turn` and `closed` events, per-arm figures in `status`.
  Its arms compare batch sizes (`one` against `batch_tasks`) under one
  join rule; this change compares two join rules at one batch size. It
  is reused, not folded: `batch_rotate: true` keeps its meaning, and
  `:rule` is a second value.
- `batch-the-tasks-that-need-a-signed-in-cli` (`coding-loop/FR-148`,
  `verification/FR-1110`) groups attended tasks that need the signed-in
  agent CLI in the person queue and the doctor. It batches work for a
  person at a machine, not tasks into a coder session, and shares no
  requirement or module with this change.
- `pace-the-loop-to-a-weekly-budget-and-tune-it-live` (`coding-loop/FR-065`)
  may move `batch_tasks` within bounds. The two settings this change
  adds are not knobs of that controller.

## Non-Goals

- Changing the session token budget, the cap `batch_tasks`, or the
  rotation rules of `coding-loop/FR-052` and `coding-loop/FR-053`.
- Reordering tasks across changes, or changes inside a line: the line's
  change order of `coding-loop/FR-038` stands.
- Choosing the rule automatically: `status` names the removal rule, and
  a person or the orchestrator sets `batch_rule: :overlap`.
- An arm for lines. A line spans hours; alternating line rules per
  session would mix the arms inside one line.
- Editing the living specs. `coding-loop/FR-002` and `coding-loop/FR-051`
  are refined by the added requirements; their headings carry U+2014, so
  a MODIFIED delta would bring the dash into this change.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-347`, `coding-loop/FR-348`,
  `coding-loop/FR-349` and `coding-loop/FR-350`.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Batch` (the affinity and the join test
  per rule), a new `Lagrange.Loop.Schedule` (the dependency graph and the
  greedy pick), `Lagrange.Loop.Runner` (`run_tasks/3` asks the schedule
  for the next task; `session_for/3` and `arm/2` take the `:rule` arm),
  `Lagrange.Loop.Plan` (`batches/3` through the same schedule),
  `Lagrange.Loop.Watch` (`lines/4` and `join/4` by line affinity),
  `Lagrange.Loop.Config` (three defaults and their refusals),
  `Lagrange.Loop.Status` (arm sessions and ramp-up, the removal rule),
  `Lagrange.Loop.PlanRun` (the planner's prompt names `{after: ...}`).
- Axonn, Reelsberry, RESHER: on upgrade the default `batch_rule:
  :affinity` forms more batches and lines with no setting.
  `batch_rule: :overlap` and `line_affinity: 1.0` restore today's
  behaviour.
