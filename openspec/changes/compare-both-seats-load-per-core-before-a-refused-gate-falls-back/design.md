## Context

`Lagrange.Loop.Gate` runs a remote seat's gate and, when the seat refuses or
the connection is lost, runs the gate locally. The seat report already
carries `load`, `ceiling` and `cpus` (`Gatehouse.HeavyRun.Seat.report/1`), and
`Lagrange.Loop.Gate.Route` already reads them for `over?/1` and `free/1`.

## Decisions

### D1 Load per core, not load against ceiling

The ceilings differ by host (the load per CPU times its CPUs), so two hosts
can both be "over ceiling" with load per core 1.6 and 7. Load per core is the
one figure that orders them.

### D2 Only a refusal waits, never a lost connection

Exit 255 means the seat is unreachable; waiting on it helps nobody, so it
falls back at once as today. Only the refusal (exit 75 with no seat line)
waits, and only while the local per-core load is above the seat's.

### D3 The wait asks again, it does not queue

Every 60 s the check asks the seat's report and, if the seat is under its own
ceiling, runs `mix gatehouse.remote` again. A queue on the seat would need
the seat to hold a place for a gate that a local run can still overtake.
At `route_wait` the check runs locally and logs why.

### D4 A refusal is told by the seat's line, not the exit status

Today every refusal leaves `mix gatehouse.remote` as exit 1, and so does a
compile error of the task itself, which happens here before anything is
sent. Options: (a) pass the seat's status through and read 75 as a refusal;
(b) also require the `gatehouse.remote: SEAT refused the run` line. (b): a
compile error never prints that line, so it can never be taken for a busy
seat and never waits; the status alone would confuse them again the day a
seat refuses with 1. A run that was not sent falls back at once and says so.

## Risks / Trade-offs

- A task waits up to 15 minutes rather than starting on a loaded host. At
  load 88 on 16 cores a local gate takes far longer than that, which is the
  measured case.
- A seat that stays at its floor refuses for the whole wait. The floor half
  of the defect (the other draft) is what keeps that rare.
