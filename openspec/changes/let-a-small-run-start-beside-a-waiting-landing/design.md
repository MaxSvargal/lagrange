## Context

A claim is refused in one function, `refusal`, which reads the waiting landings first. The memory rules below it stay the ones that admit a run.

## Decisions

### 1. The invariant

A waiting landing keeps its place and the memory it needs; a lane run that fits beside that need starts.

With `room` the free memory less the reserve and the growth still due, `need` the expected memory of the waiting landings and `peak` that of the claim, the claim starts when `peak + need - back <= room`. `back` is what the runs admitted before the oldest landing's wait are counted at, and it counts only where `room < need`: the landing waits for those runs anyway. A run admitted since the landing came is due in `room` and never in `back`, so small runs cannot add up to the landing's memory.

### 2. The bound

The estimate can be wrong, so the exception ends after the 95th percentile of the wall time of the last 40 runs: by then the runs the landing found have ended, or it is not memory it lacks. From then on the hold is whole, as before. The landing waits longer by that time and the wall of one small run at most. Under ten recorded runs there is no measure, and the hold is whole from the start.

A fixed number of seconds was not taken: the wall time of a check differs by host and repository.

### 3. Only a wait for memory

A landing that waits for the CPU pressure or a seat is held back by any run, so there every lane claim yields as before.

### 4. Exit 75 for a memory end

The entry already answers 75 for "no verdict", and the lander, the hotfix path, the train and the remote runner read it so. The exit is changed at its one source, and only two readers needed a rule: the loop's classifier, which can find a failing test printed before the kill, and `mix lagrange.ship`, which named every failed step red. A run that failed by itself after the kernel ended one of its processes is counted too: its failure can be that process.

## Risks

- A run that always needs more than the slice exits 75 each time. Its row counts at the larger of its recorded memory and the fallback, so it waits for more room each time, and the line names the limit.
