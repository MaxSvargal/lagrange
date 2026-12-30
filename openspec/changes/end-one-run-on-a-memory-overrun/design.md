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

### D5. What a started run still owes

`Gatehouse.HeavyRun.Room.group/1` reads the anonymous memory of each service in the slice. Units are one kind when they run the
same work: loops and answers, lanes, seats' runs. A unit is expected to reach the median of its kind, a loop or an answer the
1536 MB of a turn at least, and owes the rest. A new turn needs that same median. The median, and not the mean, keeps one odd
run of 15656 MB from holding every other one, as `deployment/FR-12301` does for seats. A unit that holds nothing has ended.
For the six turns of 2026-12-30 this gives 2001 MB for a turn and 1650 MB due, where the old reading had 1536 MB and 0.

`lagrange-lane-gate` computes the same sum in `units_due` for loops, answers and lanes. Its own runs keep their recorded
peaks in `growth_due`. No live unit records its peak of anonymous memory, so the recorded rows cannot serve the loops.

### D6. One payment for a tick

The watch reads the memory once per tick, before the answers, and the reading says how many starts it pays for. Answers
take from it first and loops get what is left. An answer that waits for another reason keeps no memory from a loop.
The profile's `answers` stays a ceiling (`coding-loop/FR-733`), and so does `coding-loop/FR-10184`.

### D7. A unit that outgrows its share is told, not stopped

The tree of 338 BEAMs passed every admission: it was one unit when it started. The watch has the anonymous memory of
each unit from the reading of D6 and opens one inbox item over the floor the host keeps free. A stop or a `MemoryMax` per unit would
also end a legitimate run at work, so the orchestrator decides.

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

A lane's own `MemoryMax` of 6 GB ends lanes that no admission can spare; it is set where the lane is started, outside this
repository. Two watches that tick in the same second can pay twice for one room. If `loop.slice` stalls again, its own limit needs work. A scope (a hand run, a task gate) takes no
`OOMScoreAdjust`; its processes would have to set it themselves.
