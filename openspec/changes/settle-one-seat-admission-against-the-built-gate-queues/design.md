## Context

`mix gatehouse.heavy status` prints the heavy queue and the scheduler
census only (`packages/gatehouse/lib/mix/tasks/gatehouse.heavy.ex:95`). A
gate run waiting for a slot of the gate slot pool, or a pre-compile waiter
of `testing/FR-1317`, is visible only in its own output.

## Evidence

Lane `dedupe-1125` (2026-11-25, `~/orch/dedupe-1125.md`) grouped every
change on main and on the unmerged lane, draft and land branches about gate
waits, load admission, seat placement and seat wall time. Of 42 approved
changes in those groups, `admit-every-gate-run-through-one-seat` is the one
whose removals reach into others: it names
`admit-pre-compile-gate-waiters-in-arrival-order`,
`size-local-gate-slots-by-measured-peak` and the gate part of
`share-one-capacity-ledger-across-a-hosts-loops` as superseded, while those
were built (2 of 3, 3 of 4) and later approved changes extend the same
queues.

The draft `keep-the-gate-seat-honest` (2026-11-14, `testing/FR-935`
modified, `testing/FR-1275`, `testing/FR-1276`, `verification/FR-1258`) was
retired in the same commit: `admit-every-gate-run-through-one-seat`
supersedes it by name, and `testing/FR-1414` to `FR-1417` built its holder
naming.

## Decisions

### D1 Read the waiters where they are

The status reads the slot pool's arrival directory (`Arrival.dir/2`) and
the heavy records as they are, so no mechanism moves to be seen.

## Risks / Trade-offs

- Under answer (b) this status is rebuilt on the one seat; the test keeps
  its scenarios.
