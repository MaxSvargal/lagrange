## Why

The owner ran an orchestrator on 2026-11-06 and 2026-11-07 until the
weekly token limit stood at 90%. In that run Opus subagents did
mechanical merges and drafted change texts. A subagent started without a
`model` runs on its parent's model, so the orchestrator's model paid for
work that does not need it. This is the owner's report, not a
measurement; `record-agent-work-in-one-event-shape` ingests the
transcripts that would measure it.

Three drafts already choose models, and none reaches this case:

- `coding-loop/FR-022` and `pace-the-loop-to-a-weekly-budget-and-tune-it-live`
  (`coding-loop/FR-065`) choose the loop's coder, planner and reviewer
  models by role and blast radius, and the controller moves a radius one
  tier at a time.
- `pick-the-model-and-effort-by-task-class` (`coding-loop/FR-164` to
  `FR-167`, on `lane/standards`) adds a class to each task of a change
  (`mechanical` or `default`) and a model per class for the loop's
  coders and for lanes started by `lane.start`.
- `route-turns-by-measured-results` (`coding-loop/FR-172` to `FR-174`, on
  `lane/team-scale`) lets the loop's scheduler prefer the cheapest
  measured provider and model for a role, radius and task class.

All three route work the loop schedules or a lane's tasks. None routes
what the orchestrator dispatches itself in its chat: a merge or a
conflict, a draft of a change, a fix of a red gate step, a design, a
review, an implementation outside a classed lane. Those dispatches carry
no class, run on an inherited model, and end with no recorded outcome, so
nobody can say whether a cheaper model would have passed.
`report-cost-speed-and-quality-each-week` reports cost per task class
for spend that names a task and treats orchestrator spend as overhead; it
decides nothing.

The owner's request of 2026-11-07: "make proposals into the platform so
the platform learns and develops itself from experience and metrics".
This draft is the second of three: routing learns from outcomes, and a
change in routing is a proposal a person approves.

## What Changes

- **Dispatch classes and a table** (`coding-loop/FR-200`). Six classes of
  orchestrator dispatch, `merge`, `draft`, `gate_fix`, `implement`,
  `design` and `review`, each with a model and an effort in
  `ops/routing.tsv`. `mix gatehouse.dispatch CLASS` prints them. The
  orchestrator names the class in the dispatch's description, and a
  `PreToolUse` hook on the agent-spawning tool refuses a dispatch whose
  model is missing or costlier than the table's, with the fix, unless the
  description carries a stated override.
- **An outcome for every dispatch** (`coding-loop/FR-201`). The session
  ingest of `record-agent-work-in-one-event-shape` gains the class from
  the dispatch's marker and an outcome, `accepted`, `rework` or `failed`,
  derived from what it already counts (hand-back, resumes, nudges) and
  settable by `mix gatehouse.dispatch.mark`.
- **A weekly review that proposes** (`coding-loop/FR-202`). `mix
  gatehouse.dispatch.review` compares tiers per class over a window and,
  with `--write`, writes a maintenance draft for a trial of the next
  cheaper tier, its adoption, the end of a failed trial, or a move up when
  rework rises. It applies nothing.
- **A move is applied from an approved draft only** (`coding-loop/FR-203`).
  `mix gatehouse.dispatch.apply CHANGE` changes one row of the table from
  the change's move file, after a person or a standing approval rule
  approved the draft; nothing else writes the table.

## Non-Goals

- The loop's own turns. Coder, planner and reviewer models stay with
  `coding-loop/FR-022`, the controller of `coding-loop/FR-065` and, when
  they land, `pick-the-model-and-effort-by-task-class` and
  `route-turns-by-measured-results`. For an `implement` dispatch of a
  lane whose tasks carry classes, the entry that `lane.start` prints
  (`coding-loop/FR-167`) is the answer once it exists; this table covers
  a dispatch with no classed task.
- Moving `review` down. A cheap review is the failure the loop exists to
  prevent; the review rules propose only a move up for it.
- A model in the choice, a random draw or a learned policy. The review
  is code over events with settings a person sets.
- Changing the table silently. No command except `apply`, run for an
  approved draft, writes it, and an agent cannot edit it directly.
- Billing, dollars as the decision unit, or per-person figures. Cost is
  shown, as `record-agent-work-in-one-event-shape` shows it, at list price
  beside tokens; the review decides on outcomes and tokens.
- Re-pricing or choosing among providers (`schedule-coder-turns-across-credentials`).

## Metric

- Orchestrator dispatches that carry a class: not measured yet; target
  95% after the first four weeks, counted by `unclassified` events.
- Dispatches that ran on a costlier model than their class's row: the
  owner's run had mechanical merges on Opus; target none without an
  `override`, counted by the hook's refusals and by `override` events.
- Accept share per class and tier, and tokens per accepted dispatch: not
  measured yet; the review prints both, and the first four weeks are the
  baseline.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-200` to `coding-loop/FR-203`.

## Impact

- `packages/gatehouse_openspec`: `Gatehouse.OpenSpec.Dispatch` (the table,
  the choice, the review rules, the draft writer, apply) and the tasks
  `mix gatehouse.dispatch`, `gatehouse.dispatch.mark`,
  `gatehouse.dispatch.review` and `gatehouse.dispatch.apply`; the
  `Gatehouse.OpenSpec.Sessions` ingest gains `class`, `override` and
  `outcome`; a `PreToolUse` hook `dispatch-model.sh` and its entry in
  `hooks/hooks.json`; the orchestrator skill's `SKILL.md` and
  `references/lanes.md`; `.gatehouse.exs` key `dispatch: [tiers:,
  window_days:, min_sample:, settle_ceiling:, rework_ceiling:, tolerance:,
  trial_every:]`.
- `ops/routing.tsv` (new, tracked) and its protected-path entry.
- `ops` (app `lagrange_ops`): the name check `orchestrator_skill_names_test.exs`
  learns the new task names.

## Consumers

- Every orchestrator of a product that installs the plugin. Cost: the
  class in each dispatch's description. Escape hatch: a dispatch with no
  class is allowed and only counted; deleting `ops/routing.tsv` restores
  the built-in defaults.
- RESHER, axonn, Reelsberry: a product keeps its own `ops/routing.tsv`.
