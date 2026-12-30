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
