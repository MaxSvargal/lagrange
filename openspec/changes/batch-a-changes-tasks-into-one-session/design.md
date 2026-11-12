## Context

`Lagrange.Loop.Batch.refusal/5` (`batch.ex:43`) refuses a task whose
write set is disjoint from the batch's. The rule exists so that a
session does not carry context that the next task does not need. Within
one change the larger part of that context is the change itself, which
every task of it reads.

Evidence, MEASURED 2026-11-13 on the loop host (read-only
`psql lagrange_loop_dev1`): `select data->>'reason', count(*) from events
where kind='rotated' and inserted_at > now() - interval '7 days' group by 1`
gave 38 rows "the task's write set does not overlap the batch's" and
3 rows "peak N plus the estimate M exceeds session_tokens 220000".

## Decisions

### D1. Same change joins, the other guards stay

The write-set test is skipped only when the task's change equals the
change of the batch's first task. The cap, the model entry and the
budget check of `coding-loop/FR-052` run first, unchanged, so a session
still rotates before it would overflow.

### D2. No new setting

A setting to turn it off would split the figures again. A product that
wants one task per session already has `batch_tasks: 1`.

## Risks

- A long batch carries more stale context into a late task. The budget
  check bounds it, and the target names a first-pass floor that would
  show the harm.
