## Why

`run-fewer-quieter-gates-within-a-budget` relaxed two of its metric
targets when its Credo move was narrowed to per-file Elixir AST rules
(`testing/FR-1031`, commit cb0f3691; debt register item 61):

- Gatehouse `lib` lines for AST rules: the target was 1,200 or fewer
  from 2,618; it became "less the lines of the rules that move to Credo,
  `MEASURED` after task 3.2".
- Unenforced rule paragraphs: the target was 0; it became 0 "without an
  owner".

The relaxation was accepted on the condition that the numbers are
measured once the change lands and the targets revisited. Nothing
schedules that measurement.

## What Changes

- After `run-fewer-quieter-gates-within-a-budget` is archived, its five
  metrics are measured on `main` on one machine and recorded as
  `MEASURED <date>`.
- Each metric that misses its original target gets a decision written
  in this change's design: the target is kept and a draft change is
  filed to reach it, or the relaxed target is confirmed with the
  measured reason.

## Non-Goals

- Changing `testing/FR-1031` or any gate. Follow-up work goes into a new
  draft change.
- Re-measuring products' gates.

## Impact

- `docs/agents/measurements.md` (or the archive file
  `bring-the-agent-docs-under-their-ceilings` creates): one record per
  metric.
- This change's `design.md`: one decision per missed target.
