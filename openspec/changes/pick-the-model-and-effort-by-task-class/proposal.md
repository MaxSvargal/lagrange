## Why

`coding-loop/FR-022` picks a coder's model and effort by its role and
its change's blast radius, so every task of a change runs on one entry.
A change mixes tasks that need judgement with tasks that do not: of the
1521 tasks on `main` (1035 open, 486 archived), 154 carry
`{no-behavior:` (MEASURED 2026-11-06, `grep` over `tasks.md`): seed rows,
doc rewrites, settings edits and the closing gate run. A `coupled`
change's gate-run task pays the `coupled` model. The controller of
`coding-loop/FR-065` can move a radius's model down a tier, but only for
all its tasks at once, so it cannot spend less on the easy ones without
spending less on the hard ones. And `status` (`coding-loop/FR-034`)
reports cost and first-pass share per role, radius and model, never per
kind of task, so nobody can tell whether a cheaper model would have done
a kind of task as well.

The orchestrator's lane mode has the same gap: a lane runs on "the model
the settings pin for the change's blast radius" (`references/lanes.md`),
and nothing records what it ran on.

## What Changes

- **A task class (`coding-loop/FR-164`).** A task may carry
  `{class: NAME}`; without one its class is `default`. The planner marks
  a task `mechanical` when its whole write set is docs, seed data or
  settings, or when it is the closing gate task, and the change's check
  reports an unknown class name.
- **A model entry per class (`coding-loop/FR-165`).** `loop: [models:
  [classes: [NAME: [model:, effort:, radii:]]]]` names the coder model
  and effort for a class within the radii it lists, default `contained`
  and `coupled`. A `critical` task always runs on its radius's entry. A
  batch never mixes classes. Config load refuses a class whose model is
  the reviewer's. A task whose check fails twice on its class entry runs
  its next repair on its radius's entry.
- **Cost and outcome per class (`coding-loop/FR-166`).** `status` shows,
  per class over the last 20 closed tasks of it, the cost per closed
  task, the first-pass share, repair rounds and escalations, and names
  the rule "class NAME does not pay" when the class costs more per closed
  task than `default` or its first-pass share is more than 10 points
  lower.
- **Lanes carry it too (`coding-loop/FR-167`).** `mix gatehouse.lane.start`
  prints the model and effort for the lane's tasks, the orchestrator
  starts the `lane-worker` agent on them, and the lane report records
  the model and effort each task ran on.

## Non-Goals

- A class for the reviewer or the planner. Their entries stay per radius;
  a cheap review is the failure this loop exists to prevent.
- A model the settings do not name. A class entry names one of the
  models `coding-loop/FR-022` already validates.
- Tuning class entries by the controller. `coding-loop/FR-065` keeps its
  per-radius knob; a class entry is set by a person until per-class
  figures exist to tune from (proposal Q3).

## Metric

- Tasks run on a cheaper entry than their radius's: 0 on 2026-11-06;
  target every `mechanical` task in a `contained` or `coupled` change.
- Cost per closed `mechanical` task against `default`: not measured;
  target lower, with a first-pass share within 10 points, shown by
  `status`.
- Lane hand-backs that record their model and effort: 0; target all.

## Risks and open questions

- **Q1. What makes a task mechanical?** Recommended: the planner's rule
  above, plus any task an author marks; the check refuses `{class:
  mechanical}` on a task whose text names a scenario id, since a task
  that proves behaviour is not mechanical.
- **Q2. Default model and effort for `mechanical`.** Recommended: the
  cheapest model the `contained` radius names, at low effort, with
  `radii: [:contained, :coupled]`; a product that names no `classes:`
  runs every task on its radius's entry, as today.
- **Q3. Should the controller tune class entries?** Recommended: not in
  this change. Once `status` holds 20 closed tasks of a class, a later
  change can add the class as a knob of `coding-loop/FR-065`.
- **Q4. Escalate after how many failed checks?** Recommended: two, the
  repair rounds after which `coding-loop/FR-004` already escalates a
  stuck task; the escalation is a run event, so `status` counts it.
- Risk: a misclassified task wastes a cheap session before escalating.
  Mitigation: the escalation bounds the waste to two checks, and the
  "does not pay" rule names a class whose escalations eat its savings.
- Risk: batches split by class grow the session count. Mitigation:
  `coding-loop/FR-034`'s batching figures already show when more
  sessions cost more; classes are usually the closing tasks of a change,
  one extra session per change.
- Risk: `start-and-hand-back-a-lane-by-command` (`coding-loop/FR-151` to
  `FR-154`) lives on `lane/agent-throughput` and cannot be in
  `depends_on` yet; it is added at its trial merge.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop` (created by `run-a-change-through-a-coding-loop`): adds
  `coding-loop/FR-164` to `coding-loop/FR-167`.

## Impact

- `packages/lagrange_loop`: the task parser (`{class:}`), the settings
  schema (`classes:`), model resolution, batching, the escalation, and
  `status`.
- `packages/gatehouse_openspec`: the class check in `mix openspec.check`,
  the planner's marking, `mix gatehouse.lane.start` and `lane.report`
  (from `start-and-hand-back-a-lane-by-command`), the orchestrator's
  `references/lanes.md`.
