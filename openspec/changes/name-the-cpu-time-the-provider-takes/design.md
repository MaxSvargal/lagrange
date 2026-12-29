## Context

See proposal.md, Why.

## Evidence

- 64 cores, half of them stolen, load 40, bound 1.0 per core: the old rule read 20 against 64 and saw room. 32 cores are left, and the load is over them.
- `Gatehouse.HeavyRun.Room` and `lagrange-lane-gate` count steal as busy and take it off the cores, so neither needed a change.

## Decisions

- **D1. One module reads the steal.** `Gatehouse.Steal` keeps readings of `/proc/stat` in a file and gives the percent between two; the verdict rows and the health pass both use it.
- **D2. A gate takes a reading as it starts**, so its row has one to compare with on a host where no health pass runs.
- **D3. A row that names a `seat` holds no `steal`.** It is written on another host than the one the gate ran on; the seat's own row holds the figure.
- **D4. The alert is held on the mean of the hour**, so one calm minute does not close it and one bad minute does not open it.
- **D5. The bound shrinks, the load stays.** The load is what waits; the provider takes cores.

## Risks / Trade-offs

- On a host with steal, a light gate waits for a heavy run sooner, the watch adds a loop later and a gate goes to a seat sooner. That is the aim. The 30 minutes that end the wait of a light gate stay.
- A gate under a minute, with no reading of the last twenty minutes before it, has no `steal` in its row.

## Forward review

### Related changes

- `count-a-hosts-effective-cores-in-its-load-rules` counts the cores of the lane gate the same way.
- `admit-coders-and-agents-by-measured-load` reads the ceiling of a seat and no steal.

### Options

Two-way door: the change can be taken back by one commit. `sar` keeps the history, but it is not installed on every host and needs a parser.

### Load and time budget

One read of `/proc/stat` and one small file per gate run, verdict and health pass.

### Complexity

One module in `gatehouse`, one check in the health pass; the rule of the bound is in one function.

### Resource bounds

Readings are kept for 24 hours.

### Recursion and re-entry

None: a reading starts nothing.

### Failure and degraded mode

A host that counts no steal, or a file that cannot be written, leaves the figure out. No gate fails for it.

### Security and tenancy

The figures are of the host and name no account.

### Public interface

The key `steal` of a verdict row; the limits `steal_percent` and `steal_minutes` of the health pass; the alert key `steal:HOST`.

### Observability

This change is the observability of the steal.

### Second and third step

Placing work by the steal of each host would need the figure of every host in one place.
