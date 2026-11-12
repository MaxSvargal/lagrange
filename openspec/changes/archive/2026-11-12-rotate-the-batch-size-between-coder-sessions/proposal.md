## Why

`mix lagrange.loop status` on the dev server compares one-task coder
sessions (158000 tokens per closed task, n=1, a trivial gate task) with
multi-task sessions (1.9M tokens per closed task, n=3). The sample is
biased: which tasks get batched depends on the tasks. A week of one
`batch_tasks` setting and then a week of the other would answer it too
slowly and with a different task mix in each week.

## What Changes

- A loop config flag `loop: [batch_rotate: true]` (default `false`)
  makes the runner give each new coder session one of two arms in turn:
  `one` (the session holds one task) and `config` (the configured
  `batch_tasks`). The first session of a run is `one`.
- The `turn` and `closed` events carry the session's `arm`.
- `status` reports per arm the closed tasks, tokens, cost, first-pass
  share and repair rounds per closed task, and says that the comparison
  is not yet meaningful while an arm has fewer than 10 closed tasks.

## Non-Goals

- Choosing the winning arm or changing `batch_tasks` from the figures.
- Arms for the planner, the reviewer or plan-mode sessions.
- Persisting the ordinal across a runner restart: a restart begins again
  at `one`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-254`.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Runner` (`session_for/3`, the `turn`
  and `closed` events), `Lagrange.Loop.Config` (the default),
  `Lagrange.Loop.Status` (the arm figures).

## Consumers

- Axonn, Reelsberry, RESHER: no change unless a host sets
  `batch_rotate: true`. Cost: with it on, half the sessions hold one task,
  so ramp-up is paid twice as often until the figures decide.
