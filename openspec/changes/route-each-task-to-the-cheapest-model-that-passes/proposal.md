## Why

The owner ran an orchestrator on 2026-11-06 and 2026-11-07 until the
weekly token limit stood at 90%. In that run Opus subagents did
mechanical merges and drafted change texts. A subagent started without a
`model` runs on its parent's model, so the orchestrator's model paid for
work that does not need it. This is the owner's report, not a
measurement; `record-agent-work-in-one-event-shape` ingests the
transcripts that would measure it.

Two approved changes already choose models by kind of work:

- `pick-the-model-and-effort-by-task-class` (`coding-loop/FR-164` to
  `FR-167`) gives a task a class, keeps a model and effort per class in
  `loop: [models: [classes:]]`, escalates after two failed checks, shows
  cost and outcome per class in `status`, and prints the entry for a
  lane's tasks at `mix gatehouse.lane.start`.
- `route-turns-by-measured-results` (`coding-loop/FR-172` to `FR-174`)
  measures each arm (provider kind and model) per cell (role, blast
  radius, task class) by cost per accepted task, picks the arm of each
  loop session start by a deterministic rule with a fixed exploration
  share, and shows the table in `status` and `metrics`.

Both route what the loop schedules or what a lane's tasks are. Neither
reaches what the orchestrator dispatches itself in its chat: a merge, a
draft of a change, a fix of a red gate step, a design, a review, an
implementation outside a classed lane. Those dispatches carry no class,
run on an inherited model, and end with no recorded outcome, so neither
change's table can hold them and nobody can say whether a cheaper model
would have passed.

The owner's request of 2026-11-07: "make proposals into the platform so
the platform learns and develops itself from experience and metrics".
This draft is the second of three. It adds no table and no review of its
own: the orchestrator's dispatches become one more kind of work in the
class table and the measured table that those two changes define.

## What Changes

- **A dispatch class is an entry of the class table, and one command
  prints its model** (`coding-loop/FR-200`). Dispatch classes (`merge`,
  `draft`, `gate_fix`, `implement`, `design`, `review`) are keys of
  `loop: [models: [classes:]]` with `radii: []`, so no loop task resolves
  to them. `mix lagrange.loop dispatch CLASS` prints the model and effort
  that the choice of `coding-loop/FR-173` gives for the dispatch cell, and
  records the choice. The repository's loop settings name entries for
  `merge`, `draft` and `gate_fix` only.
- **A hook warns, never blocks** (`coding-loop/FR-201`). The orchestrator
  names the class in a dispatch's description; a `PreToolUse` hook adds
  one line of context when the model is missing or is not one of the
  class's arms, or when no class is named. The weekly measured table, not
  the hook, shows what a costlier model cost.
- **Every dispatch ends with a class and an outcome** (`coding-loop/FR-202`).
  The session ingest sets the class from the marker and an outcome,
  `accepted`, `rework` or `failed`, derived from what it already counts,
  and `mix gatehouse.dispatch.mark` can correct it.
- **Dispatches are rows of the measured table** (`coding-loop/FR-203`).
  The cost per accepted task, first-pass share and tokens that
  `coding-loop/FR-172` computes and `status` and `metrics` show include
  the classified dispatches, so the same rule that routes loop turns
  routes dispatches.

## Non-Goals

- A second table, a second review or a second approval path. Class
  entries are the settings of `coding-loop/FR-165` and are edited as they
  are; the arm choice is `coding-loop/FR-173`'s, replayable from events.
  There is no maintenance draft that moves a row.
- The loop's own turns and a lane's tasks: `pick-the-model-and-effort-by-task-class`
  and `route-turns-by-measured-results`.
- Denying a dispatch. The hook warns, as the waste hook of
  `learn-agent-practices-from-run-metrics` does, and has no override:
  a costlier model shows up in the weekly measured table.
- A class for the `review` or `design` dispatch in the shipped settings.
  Their entries are a person's to add once the table shows a cheaper arm
  holds.
- Dollars as the decision unit or per-person figures; `coding-loop/FR-172`
  uses weighted tokens.

## Metric

- Orchestrator dispatches that carry a class: not measured yet; the first
  four weeks are the baseline, counted by `dispatch_warned` events of
  kind `unclassified` against classified `agent_usage` events.
- Dispatches whose model was not an arm of their class: counted by
  `dispatch_warned` events of kind `no_model` and `off_arm`; the owner's
  run had mechanical merges on Opus.
- Cost per accepted dispatch per class and arm: not measured yet; the
  table of `coding-loop/FR-203` prints it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-200` to `coding-loop/FR-203`.

## Impact

- `packages/lagrange_loop`: `mix lagrange.loop dispatch` and its MCP
  tool; `Lagrange.Loop.Route` (from `route-turns-by-measured-results`)
  reads classified dispatch records as finished tasks of the cell and
  `status` and `metrics` show them; `loop:` key `route: [dispatch_arms:]`.
- `packages/gatehouse_openspec`: the `Gatehouse.OpenSpec.Sessions`
  ingest gains `class` and `outcome`; `mix gatehouse.dispatch.mark`; a
  `PreToolUse` hook `dispatch-model.sh` and its entry in
  `hooks/hooks.json`; the orchestrator skill's `SKILL.md` and
  `references/lanes.md`; `.gatehouse.exs` key `dispatch: [warn:]`.
- The repository's loop settings: class entries `merge`, `draft`,
  `gate_fix` with `radii: []`.
- `ops` (app `lagrange_ops`): the name check `orchestrator_skill_names_test.exs`
  learns the new task names.

## Consumers

- Every orchestrator of a product that installs the plugin. Cost: the
  class in each dispatch's description. Escape hatch: a dispatch with no
  class passes with one line and is only counted; `dispatch: [warn:
  false]` silences the hook.
- RESHER, axonn, Reelsberry: a product names its own entries under
  `classes:`; with none, every dispatch is unrouted and runs as today.
