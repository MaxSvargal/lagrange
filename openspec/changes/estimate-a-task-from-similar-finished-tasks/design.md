## Context

Each task's run event records its estimate, its actual size (peak
context less the session's context at its start) and the session's peak
(`coding-loop/FR-052`). Task lines carry markers (`{no-behavior: ...}`,
`{person: ...}`, `{needs: ...}`) and name files in backticks. The
readiness check of `verification/FR-1178` prints findings at approval.

## Goals / Non-Goals

**Goals:** a measured estimate for every task with enough history, and a
visible warning for one too large for a session. **Non-Goals:** those of
the proposal.

## Decisions

**D1. Features a task line already has.** Kind from its marker (none
means behaviour; `measurement` when the no-behavior reason says so);
`files` the count of distinct backticked paths; `package` the first
path's `packages/NAME` or top directory. No text embedding.

**D2. Nearest by a fixed order.** Neighbours are finished tasks of the
same kind; ordered by same package first, then by |files difference|,
then newest; the first seven; the prediction is their median actual
size. Fewer than five of the same kind: no prediction.

**D3. Advice at approval, use at runtime.** The readiness check warns;
it never blocks an approval. The runner's rotation uses
max(declared, predicted), so a too-small typed figure no longer starts a
large task at the end of a session.

**D4. Half a session is the split line.** A task predicted over
`session_tokens / 2` cannot share a session and risks the hard limit of
`coding-loop/FR-053`; the warning names both figures.

## Risks / Trade-offs

- [Thin history for a new kind] -> no prediction, today's rule.
- [Outliers] -> the median of seven.

## Reuse record

- Task run events of `coding-loop/FR-052`: the history.
- Task markers parser of `Lagrange.Loop.Tasks`: reused for kind and paths.
- Readiness findings of `verification/FR-1178`: one warning kind added.

## Forward review

### Related changes

- `route-each-task-to-the-cheapest-model-that-passes` (per-class cost; complementary).
- `report-cost-speed-and-quality-each-week` (cost per task; reads the same events).
- `count-each-call-once-against-the-session-spend` (session spend; unchanged).
- `pace-the-loop-to-a-weekly-budget-and-tune-it-live` (weekly budget; can use predictions).

### Options

Two-way door: advisory output and one rotation input.

### Load and time budget

One query over task events per change; milliseconds.

### Complexity

O(n log n) in finished tasks of a kind.

### Resource bounds

Reads at most the last 2000 finished tasks.

### Recursion and re-entry

None.

### Failure and degraded mode

No store: no prediction, today's rule, and the readiness check says it could not read the history.

### Security and tenancy

n/a: reads the loop's own events.

### Public interface

`mix lagrange.loop estimate CHANGE`; one readiness warning.

### Observability

The run event records `predicted` beside `estimate` and `actual`, so the metric is computed from events.

### Second and third step

Weight features by measured error once a month of predictions exists.
