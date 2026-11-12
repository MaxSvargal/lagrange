## Why

A coder session that closes one task costs six times the tokens of one
that closes several, and its first pass is worse. MEASURED 2026-11-13,
`mix lagrange.loop status` on the loop host (the orchestrator's 7-day
figures in brackets):

| Session shape | Sessions | Tokens per closed task | Ramp-up per closed task | First pass |
|---|---|---|---|---|
| one task | 11 (13) | 3,459,456 (3,883,285) | 1,588,928 (1,467,000) | 64% (62%) |
| several tasks | 6 (3) | 568,179 (275,305) | 178,963 (154,629) | 89% (86%) |

The sessions hold one task because the batch rule cuts them, not because
the changes have one task. MEASURED 2026-11-13 from the loop store's
`rotated` events of the last 7 days: 38 of 41 rotations give "the task's
write set does not overlap the batch's"; the other 3 are the session
budget. `coding-loop/FR-051` admits a next task only when its write set
(the backticked paths and the contract's test files) overlaps the
batch's. Two tasks of one change usually name different files, so each
starts a new session that reads the same proposal, design, specs and
tasks again.

## What Changes

- A next task of the change the batch already holds joins the batch
  whatever its write set, while the cap (`batch_tasks`), the model entry
  and the session budget (`coding-loop/FR-052`) still admit it
  (`coding-loop/FR-347`).
- Between two changes of one line the write-set rule of
  `coding-loop/FR-051` stays as it is.
- The `rotated` event keeps its reason, so `status` and `metrics` show
  how many rotations the write set still causes.

## Non-Goals

- Changing `batch_tasks` (default 6), the model routing or the session
  budget.
- Reordering tasks to grow a batch (`coding-loop/FR-051` still forbids
  it).
- Deciding the `batch_rotate` experiment (`coding-loop/FR-254`); its
  `one` arm keeps holding one task.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-347`, the tasks of one change share
  a coder session.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/batch.ex`: `refusal/5` lets a
  task of the batch's change join without a write-set overlap.
- `packages/lagrange_loop/lib/lagrange/loop/runner.ex`: passes the
  task's change to `Batch.refusal/5`.
- `packages/lagrange_loop/lib/lagrange/loop/plan.ex`: the plan preview
  uses the same rule.

## Target

Over 7 days of `mix lagrange.loop status` on the loop host after the
change lands: ramp-up per closed task below 400,000 tokens across all
coder sessions, tokens per closed task below 1,000,000, write-set
rotations at most 10% of all rotations, and first pass at or above 80%.
If first pass falls below 75%, the change is reverted by a follow-up.
