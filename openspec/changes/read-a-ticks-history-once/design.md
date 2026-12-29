## Decisions

- **One walk, then lookups.** `git log --grep='^Task: '` over the base and `HEAD` gives every change and task that landed. A wait is met when its pair is in that set, by the trailers `task_commit/4` reads. A wait on a change is still asked of its files.
- **Refs that name one commit are one ref.** The base and `HEAD` of a view are most often equal, so each is resolved first.
- **A waiting review reads `--name-only`.** The patches are built when a review runs.
- **The runner's own withdrawals have one test each beside the text they write**: `Blocked.reread?/1`, `Inbox.done?/1`, `Settle.retried?/1`. `Failures.class/1` reads the three.

## Forward review

### Related changes

- `batch-the-loops-verbs-and-its-tick` (`coding-loop/FR-12410`, `coding-loop/FR-12413`): the claims in one push and the first kind of withdrawal; both stay.
- `compose-the-watch-tick-from-declared-passes` moves the passes; the functions keep their signatures.

### Options

Two-way door: each part can be reverted alone. A cache of the waits by commit was the other option for the first part; it needs an owner and an end, and one walk of 0.4 s needs none.

### Load and time budget

One walk of the history per tick in place of up to 96, no patch in a tick that waits. Target: the tick under its budget of 30 s.

### Complexity

One function in `Blocked` and one in `TrainReview`; two predicates.

### Resource bounds

The walk returns the messages of task commits alone: 2589 of 14230 today, a few megabytes read once and dropped with the tick.

### Recursion and re-entry

None: both reads are pure.

### Failure and degraded mode

A history that cannot be read meets no wait, as before: each change waits one more tick.

### Security and tenancy

No tenant data and no rights are involved.

### Public interface

None; the three predicates are internal to the package.

### Observability

The tick's `hot` list no longer names the two functions, and `tick=` falls.

### Second and third step

None planned.
