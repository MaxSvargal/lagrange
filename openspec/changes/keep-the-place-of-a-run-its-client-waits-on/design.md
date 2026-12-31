## Forward review

### Related changes

- `wait-for-a-lane-gate-seat-instead-of-refusing` and `admit-whole-suite-runs-one-at-a-time-and-say-the-place` change who may wait in the queue; this change says how long a run already in it stays.
- `deployment/FR-12262` keeps the place of an attached run's ticket while its client asks again; this change gives a detached run the same rule.

### Options

1. The bound counts from the last sign of a client: chosen. The run directory already stands for the run, its waiter sees the sign on its next look, and the ticket of `deployment/FR-12262` works the same way.
2. A run sent again takes back the age of the expired one: refused. It needs a record of expired runs and a rule for how long that lives, and the run still leaves the queue for a while.
3. A longer bound: refused. Under load any fixed figure is passed, and a run nobody waits on would hold its place as long.

### Load and time budget

One empty file per poll of an attached client (5 s) and one removal per look of the waiter.

### Resource bounds

A run nobody asks for leaves after `LANE_GATE_MAX_QUEUE_S`. An attach whose session ended stops asking at its next poll.

### Recursion and re-entry

The waiter removes the sign it has read, so one ask counts once and no clock of a client is compared.

### Failure and degraded mode

A sign that cannot be written leaves the old bound. A fault before the seat is 75, which every client already asks again on. A client whose memory of runs is closed keeps its own; the check host still answers a second send of a queued tree with the same run (`deployment/FR-533`).

### Security and tenancy

The memory is open to the group that already shares the repository. A host it names is followed only when the account's own settings name it.

### Public interface

No new argument. `lagrange-lane-run` may end with 255 where a host's fault gave 1.

### Observability

`status ID` and `queue` as before; the line of an expired run says that nobody asked for it, and an entry a fault ended says that nothing ran.
