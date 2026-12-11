## Context

178 runs the lane gates of the lanes it hosts and is their first check host; 130 is the second. The owner allows 130 only as an overflow, under 80% CPU (grant 26, 2026-12-05).

## Decisions

- D1. The seat's answer is the one source of truth for "busy". The entry already refuses with 75 when the host's load net of steal is over its bound or its CPU pressure is (`deployment/FR-1586`, `deployment/FR-2027`); the client does not read the load again. 255 counts as busy for passing the run on, as `lagrange-mix` counts it.
- D2. A further host is asked with `--fallback`, so its entry applies the 80% ceiling of `coding-loop/FR-1919`. The 5 points to 85% are that change's margin (its design D2); no second test here.
- D3. Every host gets the first row's key, as `lagrange-mix` does (`admit-a-fallback-run-under-a-cpu-ceiling`, Non-Goals).
- D4. Busy-wait off goes in `lagrange-as`, the one way the roles start a toolchain command as an account, not in each caller: it resets the environment, so a flag set by its caller never reached the VM. The login shell gets a host-wide profile file, which covers every pool account with one file and no per-account list. Releases start from systemd units, not login shells, so `testing/FR-908`'s "releases carry neither" holds.
- D5. The default wall time is the heavy wall time of a lane-gate seat, 14400 s (`lagrange_loop_lane_gate_max_seconds.heavy`, `deployment/FR-448`), so a run is bound the same whether it reaches the queue through a seat or through `lagrange-prepush`.

## Forward review

### Related changes

- `bound-a-focused-run-and-send-it-without-a-build` (`testing/FR-1554`, approved): its client gains the host list; its scenarios stand.
- `admit-a-fallback-run-under-a-cpu-ceiling` (`coding-loop/FR-1919`, draft): its `--fallback` admission on the entry is what a further host applies; this change only sends to it.
- `keep-checks-moving-on-a-busy-loop-host` (`deployment/FR-2306`, approved): the owner's user units keep its `environment.d` file; this change covers what that file cannot reach.
- `bound-every-gate-wait` (`testing/FR-1397` to `FR-1401`, approved): its quiet bound stays; the wall time bounds the busy run it cannot see.

### Options

Two-way door: each part is one script hunk, one template line, one role task or one default, removable alone. Rejected: reading the primary's load from the client (a second source of truth beside the entry's refusal); setting `ERL_AFLAGS` in each caller of `lagrange-as` (its environment reset drops it).

### Load and time budget

One more ssh per busy round to the second host; nothing on a primary that takes the run. No new process in `lagrange-as` or a login shell.

### Complexity

One loop in a shell script, one `case` in `lagrange-as`, one profile file, one option read in `Gatehouse.HeavyRun.Queue.enqueue/2`.

### Resource bounds

The overflow is bounded by the further host's 80% ceiling and the client's `--wait`; every queued heavy run by its wall time.

### Recursion and re-entry

None. A further host's entry never passes a `--fallback` run on.

### Failure and degraded mode

A host that does not answer passes the run on; none answering exits 255 with the hosts named. An entry older than `--fallback` answers its usage line with exit 2, which the client returns: the hosts need the converge of task 4.2.

### Security and tenancy

No new key or grant: every host is reached with the first row's key, as today's mix shim does.

### Public interface

`LANE_RUN_HOST` takes a list; `.gatehouse.exs` gains `heavy: [wall_s:]`; `/etc/profile.d/lagrange-busy-wait.sh` is new.

### Observability

The client says which host refused and which it asks next; a run at its wall says `the run's timeout passed; stopping it`, exits 124 and leaves a `timed_out` ticket.

### Second and third step

After the converge, measure 178's load net of steal and 130's CPU for a day (task 4.2); if 130 stays idle while 178 is over its bound, send `lagrange-mix`'s and the heavy queue's routes the same way.
