## Context

Source: `~/manual/review-1219/holds-watch.md` (invariants I1-I8, defects
D1-D4, D8, D12, tests T1-T3, fixes F1, F3, F5) and `landing.md` D5.

## Decisions

- **D1. One step wrapper.** `Watch.step/4` records the step's name, runs it,
  and on any raise, throw or exit (a `{:shutdown, _}` exit passes, the pin's
  restart) opens the critical item `tick-step:NAME`, records the failure and
  returns the step's fallback. The tick returns `steps`, `failed` and
  `complete`; a complete tick syncs the `tick-step:` items, closing the ones
  that passed. The start decision is one step: when it raises, the checks
  that read its decision skip and the rest run.
- **D2. Liveness only for a complete tick.** `mix lagrange.loop watch`
  stamps `watch_tick:` only when `complete` is true, so the external `ticks`
  check sees a held or partial watch.
- **D3. Health checks by name.** `HealthPass.findings/1` is a keyword list of
  named checks; `check/3` turns a raise into the finding
  `health-check:NAME`, critical through the item severity prefixes.
- **D4. Hold bounds.** `until` is required; `Hold.Bound` fills it when a
  placer gives none: the time of `lifts: "itself at ISO"`, else a day for a
  self-lifting hold and a week for any other. The migration backfills the
  same way. `LimitHold.place/4` writes `until`; `latest/1` reads it.
- **D5. Expiry.** `HoldExpiry.tick/2`, a watch step after the spend lapse,
  lifts self-lifting holds past `until` in one bulk update and syncs one
  `hold-expired:` person item per other expired hold of the repository.
- **D6. Delivery waits.** The answer clause of `coder_turn` maps a
  `{:limited, _}` or `{:no_egress, _}` refusal to `{:limit, text}`;
  `Runner.answer/4` returns `answer: limit refused: ...`, which
  `Runner.wait?/1` counts as a wait, like a slot wait.
- **D7. Reap by host and boot.** `Reap.mark/0` records the boot id;
  `gone/3` reaps an answer on another host unless that host holds a live key
  of the loop, and one on this host from an earlier boot.
- **D8. Totality.** `Train.intake/4` settles any other outcome; `Pin.settings/3`
  rescues any exception.

## Tests

- T1 `watch_liveness_property_test.exs`: random limit hits, holds of every
  lifts form, answers on this host, another host, an old boot or a dead
  pid, crashes and clock moves, real store; after the largest bound every
  run ended, runs under a live owner or waits on its ask, and every hold is
  lifted or waits on an open critical person item.
- T2 `watch_tick_steps_test.exs`: a clean tick lists its steps; each step
  faulted alone leaves the others running, opens its critical item and
  leaves the tick incomplete; the same for each health check.
- T3 `hold_lifters_scan_test.exs`: every `Ash.create!(Hold, ..., action:
  :place)` in `lib/` passes `until` or a `lifts` form a lifter reads.

## Forward review

### Related changes

`alert-an-undelivered-answer-and-a-slow-watch-tick` and
`lift-holds-and-restart-failed-loops-on-their-own` (approved) lift holds and
alert deliveries on their own conditions; this change adds the bound every
hold and step lacked and changes neither's rule.

### Options

Two-way door: per-instance rescues at the review's file:line sites (rejected: the next
step or hold shape reopens the class); a required `wait_until` on every run
park (deferred: a wider store change, review F2).

### Load and time budget

A tick adds one bulk update and one read of the active holds of one
repository; a step adds a process dictionary write. The health pass adds
nothing but the rescue frame per check.

### Complexity

One step wrapper, one check wrapper, one change module, one watch step, one
migration, one wait clause and one reap clause.

### Resource bounds

The expiry read is bounded to the active holds of one repository past their
until, served by the open-hold index; one item per expired hold and per
failed step, kept single by its key.

### Recursion and re-entry

None: a step's item is opened once by key; the next complete tick syncs the
`tick-step:` items.

### Failure and degraded mode

A raising step gives its fallback and the tick goes on; a raise while the
item is written is logged and the tick goes on; a `{:shutdown, _}` exit
still restarts the watch.

### Security and tenancy

No new input: holds, items and runs are the loop store's, keyed by
repository.

### Public interface

`Lagrange.Loop.HoldExpiry.tick/2`, `Lagrange.Loop.Store.Hold.Bound`,
`Lagrange.Loop.Runner.wait?/1`, the tick decision's `steps`, `failed` and
`complete`, the item prefixes `tick-step:`, `hold-expired:` and
`alert:health-check:`.

### Observability

One critical item per failed step, failed check and expired person hold;
the watch log line `watch tick step NAME raised`; the liveness row stops
moving while a tick is incomplete, which the external `ticks` check reports.

### Second and third step

Deadlines on every run wait (`wait_until`, review F2) and a keeper that
renews only on runner progress (F4).

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/watch.ex` (`ticked/3`),
`packages/lagrange_loop/lib/lagrange/loop/health_pass.ex` (`findings/1`),
`packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex` (`place/4`,
`latest/1`), `packages/lagrange_loop/lib/lagrange/loop/reap.ex` (`gone/2`),
`packages/lagrange_loop/lib/lagrange/loop/runner.ex` (`coder_turn/4`),
`packages/lagrange_loop/lib/lagrange/loop/delivery.ex` (`answer/3`).
