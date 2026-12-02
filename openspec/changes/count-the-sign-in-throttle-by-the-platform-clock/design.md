## Context

`Throttle.Counter` is `use Hammer, backend: :ets` with the default
fixed-window algorithm, which reads `Hammer.ETS.now/0`.
`Throttle.over/3` computes the wait from `System.system_time/1`. Both
are wall-clock and neither is reachable from a test.

Reuse record: Hammer's `:algorithm` option, `Lagrange.Engine.Clock`,
`LagrangeTestKit.Clock`. New: one algorithm module.

## Decisions

### D1 A Hammer algorithm module, not a new counter

`LagrangeWeb.Auth.Throttle.ClockWindow` implements the fixed-window
algorithm Hammer's ETS backend calls, with `now` from
`Lagrange.Engine.Clock.now/0` in milliseconds. `over/3` reads the same
clock. Alternative: a hand-written ETS counter (rejected: duplicates
Hammer's table, cleanup and supervision).

### D2 The sweep stays on the system clock

Hammer's cleanup runs in the counter's own process, where no test clock
is bound, and deletes entries whose window ended by the system clock.
A test therefore freezes the clock at or after now (the test kit's
default), never in the past, or the sweep may drop its counts.
Alternative: bind the sweep to the frozen clock (rejected: the freeze
belongs to one test and the counter serves every test at once).

## Risks

- A test that freezes the clock and never advances it keeps counts
  until the window ends by that clock; each test uses fresh addresses,
  as Axonn's already does.

## Open questions

None.
