## Why

After a deploy on the Axonn production host every site was requested at
once, and no site came up: every visitor got the 503 "Starting" page. The
host ran with `LAGRANGE_EVICT_PRODUCTION_IDLE_MS=0`, 18 always-running
published sandboxes of about 450 MB each and one gateway of 5459 MB.
`Lagrange.Hosting.Beam.Eviction.make_room/3` treats a sandbox as idle when
nothing happened to it within the idle window
(`packages/lagrange_hosting/lib/lagrange/hosting/beam/eviction.ex:273`); with a
window of 0 that is every running sandbox, including one that started two
seconds earlier. Each start stopped the previous one, whose next request
stopped another, and `Eviction.rewarm/0` queued the evicted ones again: 75
evictions an hour and a carousel no visitor got off. The tests of
`sandbox/FR-325` and `sandbox/FR-329` seeded sandboxes idle for minutes or
days and called `make_room` once, so nothing exercised a start against a
sandbox that had just started.

## Evidence

- 2026-11-27, operator, Axonn production: log lines such as
  `hosting: evicted production sandbox X (... last visited 16:34:48), freeing 534MB for Y`
  printed at 16:34:50, 75 an hour, and 503 for every site.
- 2026-11-27, operator, in chat (given in Russian, recorded here in English):
  "Fix these carousel bugs and test them properly. Our current tests are
  garbage if they cannot catch this."

## What Changes

- **An eviction floor (`sandbox/FR-325`, `sandbox/FR-329`).** A sandbox that
  started, changed state or served a request within the floor is never an
  eviction candidate, preview or production. The window used is the larger of
  the configured idle window and the floor. The floor is 5 minutes,
  `:evict_floor_ms` in the `Lagrange.Hosting.Beam.Eviction` config, set by
  `LAGRANGE_EVICT_FLOOR_MS`.
- **A start with no candidate waits.** It takes the existing capacity wait
  (`Lagrange.Hosting.Workers.AwaitCapacity`, a recheck every 1 to 30 s), and
  its visitor sees the starting page until room frees. No new mechanism.
- **A re-warm feeds no carousel (`sandbox/FR-336`).** `rewarm/0` already
  queues only what fits without stopping anything (`Placements.room_for?/1`);
  the queued or visitor start that finds the room gone obeys the floor.
- New scenarios that drive round-robin requests through the real start path
  on an over-subscribed gateway with both windows at 0.

## Non-Goals

- No fairness rotation between sites under sustained over-subscription: the
  working set that fits stays up, the rest wait.
- No change to the eviction order, the plan ranking or the activity signal.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `hosting`: `sandbox/FR-325`, `sandbox/FR-329`, `sandbox/FR-336` (modified).

## Consumers

- Axonn and Reelsberry take the floor with the pin, with no call change. An
  operator who set `LAGRANGE_EVICT_IDLE_MS` or
  `LAGRANGE_EVICT_PRODUCTION_IDLE_MS` below 5 minutes gets 5 minutes; to go
  lower, set `LAGRANGE_EVICT_FLOOR_MS` too.

## Impact

`Lagrange.Hosting.Beam.Eviction` and the hosting extension's settings table
(`Lagrange.Hosting.Extension`). The apps named: lagrange_hosting.

## Metric

Evictions of a sandbox within 5 minutes of its start or last request: target 0.
