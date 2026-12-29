## Evidence

- From the orchestrator's brief of 2026-12-24, host 178: 12 of 12 RESHER loop runs ended `failed` in phase `boot` with no critical item.
- `Lagrange.Loop.Watch` records a run whose process is gone as an `orphaned` event with the unit and the tail of its journal, and counts tries per change. Nothing compared the deaths of different changes, so each change spent its own tries on the same fault.

## Decisions

- One module, `Lagrange.Loop.BootDeaths`, reads the runs and events the watch already records; no new table or event.
- Two texts are the same when `Lagrange.Loop.Spend.shape/1`, which the drift items use, gives one shape. The service manager's own lines are left out first, since they name the unit and its times.
- Runs a person stopped or abandoned count neither way.
- The item closes only when a run got past `boot`. The probe is an ordinary run of the next change, so it needs no path of its own.

## Forward review

### Related changes

`heal-the-loops-own-stalls` retries a failed delivery; `start-the-loops-units-with-a-true-environment` mends the fault measured here. This one reports the next such fault, whatever it is.

### Options

Two-way door: a revert removes it. Stopping all starts would need a person to begin again; one probe finds the repair by itself.

### Load and time budget

Two bounded reads per tick, and an item write only when the text changed.

### Complexity

One module of three queries, one line in the decision and one word in the critical keys.

### Resource bounds

The newest 50 runs of the repository.

### Recursion and re-entry

None: the item starts nothing.

### Failure and degraded mode

The step runs under the watch's `step`: a failure is its own item and holds no start. A change that used up its own tries is not started as a probe; when all have, the item stays until the base moves or a person starts a run.

### Security and tenancy

The item holds the journal lines the `orphaned` event already holds.

### Public interface

New: `Lagrange.Loop.BootDeaths.check/2` and `probe/2`.

### Observability

The item `boot:runs`, and the reason beside each waiting change.

### Second and third step

None planned.
