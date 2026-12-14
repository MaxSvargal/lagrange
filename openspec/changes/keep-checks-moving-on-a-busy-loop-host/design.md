## Measurements

MEASURED 2026-12-09 on 217: load average 36 to 46 on 16 cores; vmstat user
60 %, system 23 %, idle 14 to 17 %, IO wait 0, about 300 000 context switches
a second; CPU pressure `some` 55 %. 89 `beam.smp`: 51 sandbox VMs, the rest
loop, train, land, heavy and prepush VMs. Of the loop account's VMs, 33 had
no `sbwt none` in their arguments or `ERL_AFLAGS`. The Axonn prepush of
`land/tails-1209` printed `held by load 34.72 over ceiling 24` with
`running: none` for over 6000 s.

## D1. A bounded load hold

`slot_pool/1` takes `load_hold:` (ms, default 300 000) and keeps `load_since`,
the clock reading when the load first held the queue's head. While the reader
names a reason and less than `load_hold` has passed, the head waits as today.
Past it, the load no longer holds that one admission; the other checks (cap,
turns, memory, database, cores) still apply. An admission past the bound
prints `lanes: <reason> held a lane <s> s; starting it` and clears
`load_since`, so the next lane waits a full bound again: under a load the run
did not cause it adds one lane per bound, never a burst. A reading under the
ceiling clears `load_since` too.

300 s is the five-minute load's own window: a hold longer than that is a load
the run's waiting did not lower.

## D2. Even weights

0f95ef0712 cut the check slices from 1000 to 50 so coders stopped queuing
behind checks; at 50 an admitted check starved instead. 100 against
`app.slice`'s 100 shares a contested CPU evenly. The heavy queue and the
lane pool already bound how many checks run.

## D3. Busy-wait off in the user environment

`Gatehouse.Budget.Schedulers` already adds the flags to the VMs a gate
starts, and skips them when `ERL_AFLAGS` holds `+sbwt`. A file in
`~/.config/environment.d` reaches every unit the user manager starts, the
loop services and `systemd-run --user` runs included, so the gate's own
merge finds the flags and adds no second copy. Running units take it on
their next start.

## Forward review

### Related changes

- `admit-a-starved-heavy-run-within-a-bound` (`testing/FR-1408`, `FR-1409`): bounds the wait before a heavy run is admitted; this change bounds the wait inside one.
- `run-the-main-prepush-on-the-loop-seats` (Axonn): moves the main prepush onto the seats; a run there meets the same hold.

### Options

Two-way door: `load_hold:` can be raised or the clause removed; the weights and the environment file are role defaults a converge restores.

### Load and time budget

One clock read per admission. Under a load the run did not cause, at most one extra lane per 300 s.

### Complexity

One state field and one `cond` clause in `slot_pool/1`; two template values; one role task.

### Resource bounds

The pool's cap, memory, turns and cores checks still bound every admission past the hold.

### Recursion and re-entry

None. A converge that finds the file unchanged reloads nothing.

### Failure and degraded mode

An unreadable load holds nothing, as before. A unit started before the converge keeps busy-wait on until its next start.

### Security and tenancy

None: no tenant data, no credentials.

### Public interface

New `slot_pool/1` option `load_hold:`; new file `~/.config/environment.d/62-lagrange-busy-wait.conf`.

### Observability

The run prints each admission past the hold with its reason and seconds.

### Second and third step

A running heavy run publishes a hold the loops read, as an aged one does (`coding-loop/FR-605`), if the hold still fires often after busy-wait is off.
