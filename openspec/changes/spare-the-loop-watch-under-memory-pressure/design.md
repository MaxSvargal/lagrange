## Context

The loop owner's `user@UID.service` is watched by systemd-oomd (`ManagedOOMMemoryPressure=auto`,
`packages/lagrange_host/priv/ansible/roles/confinement/files/user-20-oomd.conf:3`). oomd kills among the leaf cgroups
under it, and on 2026-12-11 it chose the loop watches over the lane-gate seat runs that held the memory.

## Decisions

### D1. The floor is a share of physical memory

`lagrange_loop_watch_memory_min_pct` (2) per watch, like the other ceilings of the loop budget, which are shares of
physical memory. The sum is written on every ancestor of `app.slice` up to `user.slice`, because a cgroup's
`memory.min` holds only as far as its ancestors' do; with `memory_recursiveprot` the floor then flows to the watch.

### D2. oomd preference on both the slice and the seat unit

oomd reads the preference of each candidate leaf cgroup, so a seat run carries `ManagedOOMPreference=prefer` itself;
the slice carries it for the run units the watch starts there. `OOMScoreAdjust=500` makes the kernel's global killer
pick a seat run too; an unprivileged user manager may raise a score, not lower one.

### D3. Memory pressure is a host refusal

The refusal ends "the host is busy", so every path that waits out a host refusal waits it out: `lagrange-lane-run
--wait`, a detached queue, a landing and the prove of main. A heavy claim with `--wait` skips the host refusal and
waits in the heavy queue on the cost; it waits there on the memory pressure as well. The bound is strict ("over"):
at 10.00 a claim runs.

## Risks / Trade-offs

- A watch restarts once on the converge that writes its drop-in.
- The slices' ceilings still sum past physical memory; this change decides who dies, not how much is admitted.

## Forward review

### Related changes

- `admit-a-gate-run-by-cpu-pressure-and-free-memory` (`deployment/FR-1586`): the host refusal this extends.
- `size-the-run-slices-by-the-hosts-role` (approved): sizes `lagrange-runs.slice` and `app.slice` per host role; the
  fit check of `deployment/FR-9176` reads `app.slice`'s `MemoryHigh` whatever it sets.

### Options

Two-way door: `lagrange_loop_watch_memory_min_pct: 0` and `lagrange_loop_lane_gate_mem_pressure: 100` turn both off.

### Load and time budget

One read of `/proc/pressure/memory` per claim judgement; one more poll read per second of a heavy wait.

### Complexity

Two shell functions and one loop condition in `lagrange-lane-gate`; five role tasks.

### Resource bounds

The floor is at most `app.slice`'s `MemoryHigh`, checked before any slice is written.

### Recursion and re-entry

None. A second converge writes nothing.

### Failure and degraded mode

An unreadable pressure file admits as before. A floor that does not fit fails the play before it writes a slice.

### Security and tenancy

None: the drop-ins belong to the loop owner and to root, as the existing slice files do.

### Public interface

New settings `lagrange_loop_watch_memory_min_pct`, `lagrange_loop_watch_units`, `lagrange_loop_lane_gate_mem_pressure`
and `LANE_GATE_MEM_PRESSURE`; a new refusal line.

### Observability

The refusal line names the reading and the bound; oomd's kills stay in the journal.

### Second and third step

Count the lane-gate runs admitted against the slice ceilings, so the ceilings stop summing past physical memory.
