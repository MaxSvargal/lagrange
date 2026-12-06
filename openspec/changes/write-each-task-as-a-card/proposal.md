## Why

The owner, 2026-12-06 (translated): "a special approach to writing specs? the best parallelism and load levelling?"
The loop can only run tasks side by side when it knows what each task touches and waits on, and today it guesses.

- RESHER (orchestrator, 2026-12-06): 204 open changes, 6562 task lines; 4170 (64%) name a file path, only 75 lines
  in tasks or proposals declare a dependency. The loop infers a coarse order: 79% of task time waits on a dependency,
  and the longest chain is 18.
- Lagrange at `baca39ef6` (design.md, Evidence): 3515 open tasks; 420 carry `{after: ...}`, 1912 `{tokens: N}`, 1665
  name a scenario id, and none declares what it writes or reads. `coding-loop/FR-348` builds the write set from the
  paths a task's text happens to name and makes a task with an empty write set depend on every earlier task.

`run-a-task-after-the-tasks-it-builds-on` (approved) orders tasks inside a change; lane lgtaskpar-1206 adds file-level
edges and batching. Both read whatever the task line says. This change says what a task line must say.

## What Changes

- **A task carries a card (`spec-process/FR-003`).** Each open task names `{writes: ...}` (files or resources it
  changes, a new file as `new:PATH`), `{reads: ...}`, `{after: ...}` (a task of its change as `1.2`, of another change
  as `CHANGE#1.2`), `{proves: ...}` (scenario ids) and `{tokens: N}` within one turn. `{after:}` keeps its meaning in
  `coding-loop/FR-348`; `{needs:}` keeps naming a host resource (`coding-loop/FR-443`). `Gatehouse.OpenSpec.Card`
  lints a change's cards and names each missing or wrong field.
- **The plan run fills a missing field and says so (`spec-process/FR-004`).** The plan run of `coding-loop/FR-017`
  fills what the tree can tell (written paths and modules, scenario ids in the text, shared-write edges, the estimate)
  and marks each filled field with `{filled: FIELD ...}`. A field a person wrote is never rewritten.

## Non-Goals

- Refusing an approval on a bad card: `check-a-change-ready-before-it-is-approved`.
- How the loop schedules by the edges: lane lgtaskpar-1206 and `start-the-task-with-the-longest-chain-first`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `spec-process`: `spec-process/FR-003`, `spec-process/FR-004` (added).

## Metric

- Open tasks with a complete card (writes, reads, after or none, proves, tokens): 0 of 3515 in Lagrange at
  `baca39ef6`. Target: every task of a change at its approval.
- RESHER task time waiting on a dependency: 79% (2026-12-06). Expected after the cards and lgtaskpar-1206's edges:
  under 40%, measured by `mix lagrange.loop metrics --chains`.

## Impact

- `packages/gatehouse_openspec/lib/gatehouse/open_spec/card.ex` (new), `packages/gatehouse_openspec/lib/gatehouse/open_spec/tasks.ex`
  (marker reading), `packages/lagrange_loop/lib/lagrange/loop/plan_run.ex` and `plan_check.ex` (fill and check).
