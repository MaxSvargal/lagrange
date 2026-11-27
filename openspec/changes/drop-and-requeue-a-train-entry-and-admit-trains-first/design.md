## Context

The train queue is run by dev2's trainq bridge, which this lane may not read or edit; the Lagrange side is the queue record and
the lander (`openspec/changes/pipeline-the-next-train-behind-the-one-in-flight`, `coding-loop/FR-1582`). The lane gate admits by
`read_load` (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:892`), which
`admit-a-gate-run-by-cpu-pressure-and-free-memory` replaces with pressure and free memory.

## Decisions

- **D1. A stop is its own outcome.** `stopped` is recorded beside `green` and `red`; it never starts a hold or a culprit search.
- **D2. One entry per branch.** `requeue` refuses when a second entry for the branch exists and says which.
- **D3. Trains first, running work never preempted.** The order only decides who takes the next free seat.
- **D4. One reading.** The train asks the admission for its decision instead of keeping a copy of the rule.

## Evidence

- Lane brief of gapdrafts-1127 (2026-11-27), item D: the verbs, the admission order and the load wait named as gaps.
- `openspec/changes/admit-a-gate-run-by-cpu-pressure-and-free-memory/proposal.md` (`deployment/FR-1586`): the admission rule; no train ordering in it.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:892`: the load reading.
- Not read: dev2's `~/orch/trainq` (outside this account), so the current verbs are named by the brief only.

## Risks / Trade-offs

- [Trains first starves lane precommits under a long train stream] -> a lane precommit waiting over `lane_wait_minutes` goes first once.
