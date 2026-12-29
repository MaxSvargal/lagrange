## Context

systemd-oomd ranks the leaf cgroups below a judged group by reclaim, then memory, and ends one at a time, waiting about
15 s, while the judged group's `full avg10` stays over its limit for its duration (20 s on Ubuntu).

## Decisions

### D1. Judge the group that overruns

A drop-in sets `ManagedOOMMemoryPressure=auto` on `user@UID.service`, as `deployment/FR-017` does on product hosts, and
`lagrange-runs.slice` sets `kill` at 60 %, the value `product-build.slice` uses. A stall elsewhere no longer reaches the runs.

### D2. The kernel picks a run by its size

Every unit the watch starts in the slice carries `OOMScoreAdjust=500`, as a lane's seat run does. A landing's or main's seat run carries
400 and `ManagedOOMPreference=avoid`. The default `OOMPolicy=stop` already ends one unit on a kernel kill.

### D3. The lane gate reads the slice's own room

`slice_short` takes the least room under a `memory.high` or `memory.max` of the slice and the groups above it, as
`Gatehouse.HeavyRun.Room` does, less the growth still due. The gate is a shell script on hosts without a build, so
it cannot call the module.

### D4. The journal line names the kill

`Crashes.unit_class/2` knows `Failed with result 'oom-kill'` in the unit's tail. Backoff, seat and order of the
restart are the existing ones.

## Forward review

### Related changes

`spare-the-loop-watch-under-memory-pressure` (its `prefer` text: SCR-001 there),
`admit-every-start-through-one-measured-room` (the same reading for turns), `size-the-run-slices-by-the-hosts-role`
(the ceilings).

### Options

Two-way door: the drop-in and the admission check revert alone and store nothing.

- Judge the runs slice (chosen). A stall elsewhere ends no run.
- Mark more units `avoid` under the manager: the stalled group still picks victims elsewhere.
- Turn oomd off for the account: a run over `MemoryHigh` then stalls the slice without end, as reproduced.

### Load and time budget

One `systemctl show` and four small reads per group on each claim, and per poll of a waiting heavy claim.

### Complexity

One drop-in, one shell function, one argument helper, one pattern.

### Resource bounds

No ceiling is raised. The wait for room ends at `LANE_GATE_LOAD_WAIT_S`.

### Recursion and re-entry

A restarted run passes the same admission. The backoff of 10 to 60 minutes keeps an overrun from repeating at once.

### Failure and degraded mode

An unreadable group admits as before. With systemd-oomd stopped, the kernel's `MemoryMax` kill still ends one unit.
Two landings alone in the slice may still be ended: `avoid` ranks them last and does not exempt them.

### Security and tenancy

None: the drop-in is root's, the slice the owner's; no new input is read.

### Public interface

The refusal "lagrange-runs.slice has R MB of its L MB ...; the host is busy", exit 75.

### Observability

`oomctl`, `memory.events` of the slice, the `oom_killed` alert, which now names systemd-oomd too.

### Second and third step

If `loop.slice` stalls again, its own limit needs work. A scope (a hand run, a task gate) takes no
`OOMScoreAdjust`; its processes would have to set it themselves.
