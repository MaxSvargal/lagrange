## Context

`lagrange-lane-gate` and `Gatehouse.HeavyRun.Room` admit a run while the room of `lagrange-runs.slice`, less a reserve and the growth still due, pays for it.

## Decisions

### 1. The invariant

A unit that cannot grow now owes no growth, and growth that is owed is charged once, so a landing starts as soon as the memory it needs is really there; the sum of what is admitted never passes the limit of the slice.

### 2. One rule for an odd run

The condition on the exact gate goes away, so `recorded_mb` reads each of its three sets of rows alike. Two odd runs of up to 39 rows still count.

### 3. The processes of a unit say that it waits

The unit's `cgroup.procs` and the `comm` of each process. A loop's agent, its tools and a gate it runs here are processes of its unit. A unit with one `beam.smp`, a `sleep`, and nothing else but that VM's helpers and the `bash`, `sh`, `flock`, `ssh` and `tee` of `lagrange-mix` and the land lock polls for a seat or the lock. The list names what may be there, so an unknown process, a second VM and a process that does not read all charge the unit as before.

The `sleep` is required because a VM alone also works: in the sample of the proposal one rose from 168 to 1636 MB with no process beside it. So a loop that waits inside its VM alone, for an answer or a turn slot, has no sure sign and is charged as before.

Not taken:
- A live ticket of the queue: it names a loop that waits for a seat, and not one that waits for the land lock or an answer.
- The turn slots of the loops: their directory is in the loop's profile, which neither reader knows, and a missing slot is no positive sign.
- The size of the unit, which is a guess.
- A VM alone: it grows by up to 881 MB in 60 s.

A waiting unit still counts in the median of its kind. So nothing is charged more than before, and a new turn needs the room it did.

A waiting lane is charged as before: an agent's session runs in it all the time.

### 4. What pays for a turn of a waiting loop

The turn asks the same reading for 1536 MB above the reserve before it starts, and is charged from its first process on. Between the two it is charged to nobody. `admit-a-run-by-what-it-really-takes` kept a charge for idle loops for this case. The time is the seconds between the answer and the start of the agent, and the reserve of 4096 MB pays for two turns in it.

## Risks

- Three turns or more that ask within the same seconds are paid for by the reserve only in part. `memory.high` then slows the slice; it ends no run.
- A turn that waits for an agent seat after its answer is not charged while it waits. It gets that seat when another turn ends.
