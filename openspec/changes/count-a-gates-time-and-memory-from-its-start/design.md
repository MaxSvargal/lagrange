## Context

See proposal.md, Why. The entry is `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`.

## Decisions

- **D1. Admission is the queue's line.** `watch_client` already reads `heavy run ID: running` to start the wall of a run with `--wait`. The same line writes `admitted/PID`; until then the run has only its `waiting/PID` file.
- **D2. Admission stays bounded.** The heavy queue admits by its own free cores and memory, and the entry tests cost and pressure once more at the running line's claim, so two runs that wake together do not both take the last room.
- **D3. The end line carries both times.** `wall_end` prints the seconds from the claim to admission and from admission to the cut. A light gate, which never queues for a heavy run, prints the wait for its seat.
- **D4. Product first is an order in the existing queue.** The queue ranks tickets by class (`coding-loop/FR-1970`). Within a class a ticket of a product goes before one of the platform, and the platform's own gate asks the queue before each heavy step. What marks a repository as the platform is an open choice, below.

## Evidence

- Check host 130, RESHER lanes of loop host 178, 2026-12-22 to 2026-12-25: 977 lane-hours, 858 of them waiting for a command (tests 508 h, compile 149 h, commit and push 145 h).
- The same product's seat runs in 3 days: 714; exit 0 114, exit 1 423, cut by 124, 129 or 143 152. The median run of the last 24 h took 60 minutes, the hour limit itself.
- 2026-12-25 15:19 MSK: 3 of the 6 build slots were held by Lagrange VMs that only waited (0.2 to 19 % CPU, up to 2 hours), and the gate counted 18.2 GB still due to admitted runs while those runs slept, so nobody else was admitted.

These figures come from the owner's brief of 2026-12-25; this draft did not measure them again.

## Forward review

### Related changes

- `hand-the-heavy-seat-on-when-a-run-goes-idle` (`testing/FR-1512`): an idle holder lets a guest in; composes, since it acts after admission.
- `send-a-gate-to-a-fallback-host-and-start-product-first`: orders the watch's starts, not the steps of a running gate.
- `free-the-loop-from-idle-waits`, `fill-the-gate-host-first`, `fill-the-turns-from-the-product-backlog-first`: no shared requirement.

### Options

Open for the approver: how the host tells the platform from a product without a new variable. Recommended: the repository whose gate runs the `gatehouse` package from its own tree is the platform. Two-way door: each part reverts alone.

### Load and time budget

No new poll: the watchdog and the queue already read these files each tick.

### Complexity

One moved call, one message and one sort key.

### Resource bounds

A platform gate can wait behind a steady stream of product runs. The aged-run rule (`testing/FR-1408`) bounds that wait.

### Recursion and re-entry

A gate asks for its next step only after its last one ended, so it never waits for itself.

### Failure and degraded mode

A run log without the running line leaves the run unadmitted and ends at the existing queue wait bound.

### Security and tenancy

None new.

### Public interface

The end line gains two numbers; readers that match `ran over its wall time of N s` keep matching.

### Observability

The end line, and the queue's status with the reason a platform step waits.

### Second and third step

Give the seat itself back while a run queues, once the seat's checkout can be prepared after admission.
