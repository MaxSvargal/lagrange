## Context

`lagrange-lane-gate` claims a seat with a lock per seat. When none is free,
or the load is over the ceiling, it prints the holders and exits 75
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:743`).
A detached entry (`deployment/FR-482`) already runs as a `systemd --user`
unit of its own, with its bundle in `lane-gate-REPO-runs/ID`. It is the
natural waiter: it can wait in its unit instead of ending.

## Decisions

### D1. The queue is one file per queued run, ordered by arrival

`lane-gate-REPO-queue/` holds one file per queued run. The file is named
`<arrival time in microseconds>-<run id>` and holds the gate and the tree.
The order is the sort order of the names, and every read and write takes
the repository's queue lock (`flock`). The detached entry writes its file
and prints `queued N`. The parent `--detach` call exits 0 on that line, as
it now does on the seat line.

The unit then polls every `LANE_GATE_POLL_S`. On each poll, under the lock,
it tries a claim only when its file is the first one whose claim can
succeed. A claim succeeds when a seat is free, the load is under the
ceiling, and there is no aged heavy run (`deployment/FR-449`). The unit
removes its file when it claims a seat, is cancelled or expires.

Attached entries read the same queue. An attached entry claims only when
the queue is empty. Otherwise it refuses with exit 75 and names the queue
length beside the holders.

Alternative: put detached runs into the heavy queue's tickets. Rejected for
now. The lane-gate seat sits outside the heavy queue (the run inside a
seat enqueues there in turn), and the approved
`admit-every-gate-run-through-one-seat` merges the two waits later.

### D2. Same tree, one entry

Before it writes its file, the entry looks for a queued file of the same
gate and tree. When it finds one, it prints that run's id and place and
ends its own unit. It removes the new run directory, so the queued run's
directory is the only one.

### D3. The stray sweep reads `/proc`

The sweep looks at the account's `beam.smp` processes. It reads each one's
cgroup (`/proc/PID/cgroup`), its command line and its parent. A process
counts as in a unit when its cgroup is a `lagrange-lane-gate-*`,
`lagrange-prepush-*`, `gatehouse-heavy-*` or loop service. A process whose
cgroup is a login session scope or the user's `app.slice`, whose parent is
PID 1 and whose command line holds a gate or test task is a stray.

The sweep runs:
- at each entry's start, before the claim;
- at each `heavy status`.

The age comes from `ps -o etimes=`, and the CPU share from the process's
ticks over its age. Ending a stray uses TERM and then KILL after 30 s, the
same as `deployment/FR-448`.

## Risks / Trade-offs

- A run queued for a long time keeps its bundle and a unit that polls. The
  expiry bounds both (3600 s by default), and a unit that sleeps between
  polls costs no measurable CPU.
- A hand run whose shell detached on purpose, under `nohup` or `setsid`,
  looks like a stray. It is ended only past the heavy wall time (4 h on the
  check host), and the log names it. A run that must outlive that should
  run in a seat.
