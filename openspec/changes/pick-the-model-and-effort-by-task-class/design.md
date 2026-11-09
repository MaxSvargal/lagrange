## Context

`coding-loop/FR-022` resolves a session's model and effort from its role
and its change's blast radius; `coding-loop/FR-051` batches tasks that
share that entry; `coding-loop/FR-034` reports per tier (role, radius,
model); `coding-loop/FR-065` tunes the model per radius one tier at a
time. A task has no attribute that could select a different entry.

Lane mode (`start-and-hand-back-a-lane-by-command`, on
`lane/agent-throughput`, `coding-loop/FR-151` to `FR-154`) starts a lane
by command and reads its report from a file its state writes. It is
named here in prose and added to `depends_on` at its trial merge. The
`lane-worker` agent of `give-every-repository-one-gate-ladder-and-lane-worker`
is the agent a lane starts as.

## Goals / Non-Goals

Goals: one marker that selects a cheaper coder entry for tasks that need
no judgement; a bound on what a wrong class can cost; figures that show
whether a class pays; the same in lane mode.

Non-goals beyond the proposal: classes for reviewer or planner; a
classifier model; controller tuning of class entries.

## Decisions

### D1 - The class is a task marker, like the other markers

`{class: NAME}` sits beside `{no-behavior:}` and `{person:}`, which the
task parser already reads, so no new file holds it and a diff shows it.
Alternative rejected: a class list in `.openspec.yaml`, which separates
the class from the task it describes and drifts when tasks renumber.

### D2 - The planner's rule is by write set

The write set is already computed for batching (`coding-loop/FR-051`).
A task whose write set touches only docs, baselines or settings, or the
closing gate task, needs no test and no design judgement; anything that
writes code or a test stays `default`. The scenario-id refusal keeps an
author from marking a behaviour task cheap.

### D3 - Class entries live under `models:`, inside the radius rule

Nesting `classes:` under `models:` keeps one place that names models,
so the existing validation (named models, reviewer distinct from coder)
covers it. `radii:` without `:critical` keeps critical work on its
radius's entry whatever the class says.

### D4 - Escalation after two failed checks

Two failed checks is the repair budget at which `coding-loop/FR-004`
already treats a task as stuck. Escalating to the radius's entry for the
next repair bounds the cost of a misclassified task at two cheap rounds,
and the `class_escalated` event makes the escalation count in `status`.

### D5 - Lane mode records what it ran on

`lane.start` writes `.gatehouse/lane.json` under the lane's git
directory (not a tracked file, like `handback.json`), holding each task's
class, model and effort; `lane.report` reads it. The orchestrator cannot
choose the model of an agent after it starts, so it starts one lane per
class.

## Reuse

- `coding-loop/FR-022` model resolution and validation: extended with
  the class lookup.
- `coding-loop/FR-051` write sets: the planner's class rule and the
  batch split.
- `coding-loop/FR-034` status: per-class figures sit beside the per-tier
  ones, from the same run events.
- `coding-loop/FR-004` repair rounds: the escalation trigger.
- `mix gatehouse.lane.start` and `lane.report` (`coding-loop/FR-151`,
  `FR-153`, on `lane/agent-throughput`): print and record the entry.
- The `lane-worker` agent (`coding-loop/FR-161`): what a lane starts as.

## Enforcement

`mix openspec.check` refuses unknown classes and mechanical behaviour
tasks; config load refuses a class on the reviewer's model; the
escalation is automatic; `status` names a class that does not pay.

## Risks / Trade-offs

- [More sessions per change] -> one extra session for the closing
  mechanical tasks; the batching figures of `coding-loop/FR-034` show it.
- [A class entry outlives a model's retirement] -> config load already
  refuses a model the settings do not name.

## Migration Plan

1. Land the marker, the check and the settings schema with no class set:
   every task resolves to its radius's entry, as today.
2. Turn on the planner's marking; tasks gain markers in new plans only.
3. Set `classes: [mechanical:]` in Lagrange's loop settings by the
   proposal's Q2; read `status` after 20 closed tasks of the class.

## Open Questions

None that change the specs; the proposal's Q1 to Q4 carry recommended
answers.
