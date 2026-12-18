## Context

See proposal.md, Why. A held run (`TaskRun` waiting with no ask, its last verdict `held`) never resumes its own loop: `Blocked.lift/2` withdraws it once its hold lifts and the change starts again. Its parked loop keeps the change's key only to wait for that.

## Decisions

- D1. The watch's `ended_with_open_tasks` ends a parked loop whose open runs are all its own holds when the change's runnable task count exceeds them; `LoopMove.finish(loop, :converged)` gives the keys back through the existing move. The change leaves `ran` and starts from the loop's branch (`resume_from`), as `coding-loop/FR-1945` restarts one.
- D2. Only the first restart after a park: once a newer loop of the change ended, the held runs are not its own and the change waits on the hold line as before, so a change whose other tasks are all skipped does not start again every tick.
- D3. The runner's `hold_parked` drops the held tasks and holds the change only when an ask waits on it or nothing else is left (`coding-loop/FR-363` stays for asks).
- D4. `Inbox.withdraw_superseded/1` leaves a run with no ask: a newer loop does not supersede a hold that lifts by itself (`coding-loop/FR-1946` stays for asks).

## Forward review

### Related changes

`keep-every-startable-change-running-and-alert-every-silent-stop` holds `coding-loop/FR-1945` and `FR-1946`, which this change narrows for held runs only. `send-a-gate-to-a-fallback-host-and-start-product-first` (lgoverflow-1218) changed the same watch file; no shared function.

### Options

Two-way door: reverted by a revert. Giving back the keys without ending the loop was rejected: `LoopMove.adopt/1` takes them again each tick. Letting a parked loop with an ask free its change was rejected: the answer resumes that loop in its worktree beside a new loop of the same change.

### Security and tenancy

None: the loop store of one repository, no tenant data, no new input.

### Public interface

None: private functions of the watch and the runner; `Inbox.withdraw_superseded/1` keeps its signature.

### Observability

The freed loop records its finish and `key_given_back` through the existing move; the new loop records `held` per held run; the change's wait line names the hold once a newer loop ended.

### Load and time budget

No new query: the held runs and the newest loops are read already; one finish per freed loop.

### Complexity

One clause in the watch, one helper, a reduce in the runner, one filter in the inbox.

### Resource bounds

No new read.

### Recursion and re-entry

D2 bounds the restart to one per park.

### Failure and degraded mode

A refused finish logs and leaves the loop parked, as today.

### Second and third step

Next, a loop parked on an ask could hand its other tasks to a new loop once the runner resumes an answered run in a loop of its own; measured first on 178 by running loops per hour.
