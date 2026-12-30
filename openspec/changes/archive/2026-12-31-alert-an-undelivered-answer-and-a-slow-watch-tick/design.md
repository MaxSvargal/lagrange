## Context

`mix lagrange.loop watch` ticks, prints `Watch.summary/2` (which holds `times` and `hot` from the decision, `coding-loop/FR-418`), and calls `HealthPass.ticked/4`, which writes the setting `tick:ROOT` with `at`, `interval` and the startable work. The health pass (`coding-loop/FR-1616`) turns findings into orchestrator items keyed by finding: `watch:ROOT` for a tick row older than `tick_periods` intervals, `asks:ROOT` for runs waiting on an unanswered ask over `ask_minutes`. Decided asks are open `ask:` items with a decision; `Delivery.recorded/1` lists them, and a started delivery records a `delivery_started` event.

## Decisions

### D1. Undelivered answers, one finding per root

`undelivered/2` reads open `ask:` items with a decision and `decided_at` older than `undelivered_minutes`, whose run has no `delivery_started` event since `decided_at`, grouped by root. For each root it reads the tick row: fresh (within `tick_periods` intervals) gives "a watch ticks for ROOT; its waiting work's cause is CAUSE" from the row's work; stale gives "the watch of ROOT last ticked at AT"; absent gives "no watch has ticked for ROOT". The act line follows: answer the cause, restart the watch, or start a watch for ROOT and set `watch: true` on its repository row.

### D2. The tick row keeps the last ticks

`HealthPass.ticked/4` takes the tick's length in ms and its hot frames from the decision and keeps the last `slow_ticks` entries under `ticks` in the row, each `{ms, hot}`, besides `at`, `interval` and work.

### D3. A slow streak, one finding per root

`slow/2` raises `watch:slow:ROOT` when the row holds `slow_ticks` entries and each took over `tick_budget_seconds`. The cause names the lengths and the frame with the highest share across them; the act line says to profile or fix that frame. The finding resolves after one tick under the budget. The `watch:ROOT` finding of `coding-loop/FR-1616` appends the last entry's length and frame when the row holds one, so a watch stuck inside a long tick names its likely cause.

## Risks / Trade-offs

- A host under load slows every tick for a while; three ticks over 30 s is the bound, and the item resolves by itself.
- A 35-minute tick reaches three entries only after about 105 minutes; the stale `watch:ROOT` finding with D3's frame covers the time in between.

## Migration Plan

None; an old tick row without `ticks` gives no slow finding until the watch writes the new fields.

## Open Questions

None.

## Forward review

### Related changes

- `alert-the-orchestrator-when-an-automaton-fails` (`coding-loop/FR-1616`, `FR-1617`): the health pass, its items and the tick row this draft extends.
- `hand-an-answer-back-to-the-watch` (`coding-loop/FR-462`): the delivery whose absence D1 alerts.
- `keep-every-startable-change-running-and-alert-every-silent-stop`: alerts crash-looping units and startable work left idle; not undelivered answers or tick length.
- `stabilize-the-watch-schedule`: tick timing; this draft only reads tick length.
- `print-the-delivery-vitals-and-alert-on-thresholds` (`coding-loop/FR-648`): the day's delivery figures and their breaches; no alert per answer or per tick.
- `resume-answered-runs-before-new-starts`: relies on D1 to show room held for a repository whose watch is down.

### Options

Two-way door: alerting in the watch itself: rejected, a watch that does not run cannot alert.

### Load and time budget

One query over open decided `ask:` items and one over `delivery_started` events of their runs per health pass; the tick row grows by `slow_ticks` small entries.

### Complexity

O(decided answers) per health pass.

### Resource bounds

One item per root per finding; the row keeps at most `slow_ticks` entries.

### Recursion and re-entry

None.

### Failure and degraded mode

A row that does not parse gives no slow finding and is read as absent for D1.

### Security and tenancy

Reads the loop database only.

### Public interface

Two finding keys and the health limits `undelivered_minutes`, `slow_ticks` and `tick_budget_seconds`.

### Observability

The two items and the `ticks` entries of the tick row.

### Second and third step

`status` and `inbox` stop running the withdraw pass that the watch already runs (`coding-loop/FR-504`), so a slow withdraw cannot also block them.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/health_pass.ex:304`,
`packages/lagrange_loop/lib/lagrange/loop/health_pass.ex:489`,
`packages/lagrange_loop/lib/lagrange/loop/health_pass.ex:506`,
`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1347`,
`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:1092`.
