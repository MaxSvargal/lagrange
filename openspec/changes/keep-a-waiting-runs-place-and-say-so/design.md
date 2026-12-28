## Evidence

- From the orchestrator's brief of 2026-12-28, host 178 (24 seats, 12 lanes, load 95 to 114 on 64 cores): loop 7ebb7bf9 stood in phase `gate` from 17:49Z to 18:57Z and held the only loop slot, so nine changes waited 66 minutes. The inbox called it `silent` and `no_output`.
- `lagrange-mix` asks for a seat, gets exit 75 and asks again each `LAGRANGE_MIX_POLL_S`. `lagrange-lane-gate` kept a queue file for a detached run only, so every detached run that came during the wait went first.

## Decisions

- One queue. A refused attached claim that names `--ticket=ID` leaves a file of the same shape in the queue directory detached runs use, ordered by the same class rank and arrival (`coding-loop/FR-1970`).
- The ticket is opt-in. An attached claim without it is refused and leaves no entry, as `deployment/FR-1612/S4` has it.
- A ticket carries its last renewal. Past `LANE_GATE_TICKET_S` (90, six polls) it holds nobody back but keeps its arrival, so a client whose connection broke for a while finds its place again; past `LANE_GATE_MAX_QUEUE_S` its file goes. No process is probed: the client is often on another host.
- The client gives the ticket up on every way out: a seat elsewhere, a run on its own host, an exit or a signal.
- A check host from before the tickets answers `--ticket` with its usage line. The client then asks without it, so hosts converge in any order.
- A loop's gates stay class `lane`. By `coding-loop/FR-1970` `land` marks a landing: every `lane` claim yields to a waiting one and it may take the reserved seats. A loop gate in that class, or in one between, would hold back every lane while any loop waits, and loop gates would stand before real landings by arrival. The place of `deployment/FR-12262` already bounds the wait to the runs that came first.
- The wait is read from what `lagrange-mix` and the lane gate print, as the output comes. Both are the only ones that know it, and a second channel would need every client to carry it.
- A place is recorded once, when the wait begins; an event per poll would be 240 rows an hour.
- systemd cannot tell a wait from work, so a delivery unit gets twice the wall bound and the watch ends it at the bound of its work (`coding-loop/FR-12304`).
- `Settle` reads parked asks only, so nothing ended a live repair: 974193bf (`repair-train-58127dc69`) went on for 90 minutes after main had passed its cause. A train review leaves no marker that turns green, so the line a finding names stands for the finding. A replaced line may still hold the defect; its landing is itself read by the next train review (`coding-loop/FR-12247`). A line common enough to stand elsewhere keeps the run going.
- A run in its turn is not cut off; the check stands before the next turn.

## Forward review

### Related changes

`make-the-land-queue-the-one-landing-path` sets the class order this keeps. `wait-for-a-lane-gate-seat-instead-of-refusing` lets a caller wait inside the gate with `--wait`; it is not done here, and a ticket serves clients that ask several hosts in turn, which cannot block in one.

### Options

Two-way door: a client without `--ticket` behaves as before. Sending the attached run detached was the other option; it loses the terminal and the kill of its caller.

### Load and time budget

One file write per poll, under the claim lock the poll already takes.

### Complexity

One flag, one file kind in an existing directory, two functions in the gate and one in the client.

### Resource bounds

One file of under 200 bytes per waiting run, removed after `LANE_GATE_MAX_QUEUE_S`.

### Recursion and re-entry

None.

### Failure and degraded mode

A client killed outright holds its place for at most `LANE_GATE_TICKET_S`. A cancel that does not reach the host within 5 s leaves the ticket to lapse the same way.

### Security and tenancy

The ticket id admits only letters, digits and `-`, so it names no path outside the queue.

### Public interface

New: `lagrange-lane-gate REPO GATE --ticket=ID`, `cancel ID` for a ticket.

### Observability

A refused ticketed claim prints `run ID of REPO queued N`; `heavy status` lists it with the queue. The loop's `seat_wait` and `seat_taken` events give the waits of a span by one query.

### Second and third step

None planned.
