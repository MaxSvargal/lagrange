## Context

`Gatehouse.Gates.Overload.start/2` runs a sampler for the whole gate, and the
gate's scheduler checks each running step's silence. The two do not meet.

## Decisions

**Decision 1: the scheduler asks through an option.** `Gates.run/2` takes
`busy:`, a `(since -> boolean)` over a monotonic millisecond time, default
false. The gate gives it `Overload.busy?/2`. A run with no overload state, as
`mix gatehouse.step`, keeps one silence.

**Decision 2: four silences, not no limit.** The check host stands near its
ceiling for hours, so a step that hangs would hold its seat until the run's
wall stop. Four times the default is one hour. Rejected: a setting for the
factor, which nobody asked for.

**Decision 3: the highest load over the silence counts.** The load falls when
the busy neighbours end, and a step they starved would be stopped in that
moment on a reading taken then. The highest reading over its silence says
whether it had the machine.

## Forward review

### Related changes

Extends `testing/FR-9173` of the open change
`speed-up-the-lane-gate-and-record-every-run`, which sets one silence and does
not speak of load. Uses the sampler and the ceiling of `testing/FR-1349`.

### Options

Two-way door: one option and one constant. A factor in the settings was the
other way, and nobody asked for it.

### Load and time budget

None in a run whose steps print. One reading of the load each heartbeat for a
step past its silence.

### Complexity

One comparison for each running step past its silence. The samples of a run
are bounded at 10 000.

### Resource bounds

No new process or file. A hung step holds its seat for four silences, one
hour, where it held it for a quarter.

### Recursion and re-entry

None. The check reads the sampler and starts nothing.

### Failure and degraded mode

When no load is read, one silence counts, as today. The gate names the limit
that ended the step.

### Security and tenancy

n/a: the check reads a load figure.

### Public interface

`Gatehouse.Gates.run/2` takes `busy:`, default false. A caller without it
keeps its behaviour.

### Observability

The proof of `main` names each step stopped for its silence, with the limit.

### Second and third step

None planned. If steps still reach four silences without a finding, the host
takes more work than it has room for, which is its admission's to fix.
