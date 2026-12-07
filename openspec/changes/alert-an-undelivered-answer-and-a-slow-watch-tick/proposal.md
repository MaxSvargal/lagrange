## Why

A decided answer reaches its run only through a watch of that repository (`coding-loop/FR-462`). When no watch ticks for the repository, the answer sits recorded and nothing says so: the health pass alerts unanswered asks (`asks:ROOT`, `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex:506`), not answered ones, and its stale-watch check reads only the tick rows that exist (`watch:ROOT`, `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex:489`), so a repository whose watch never ran has no row and no alert.

A watch whose tick grows slow starves every repository it serves, and the only trace is its summary line: the tick's phase times and its hot frames (`coding-loop/FR-418`, `packages/lagrange_loop/lib/lagrange/loop/watch.ex:1347`) are printed and not kept. The tick row the health pass reads holds `at`, `interval` and the startable work (`HealthPass.ticked/4`), not the tick's length.

## Evidence

- On 217 the repository rows of lagrange and axonn had `watch: false` until 2026-12-07; decided asks sat undelivered for days with no alert.
- With 132 waiting runs a watch tick took 58 to 62 s, and the watch's own summary said `hot Lagrange.Loop.Inbox.withdraw/3=73%`; it was fixed by hand in Lagrange 26ec6261 ("Pick a change's tasks once per withdraw pass").
- At Lagrange fed88ccb the lagrange watch's tick took 2087889 ms (35 min), of which `withdraw` took 1955555 ms (93%), with `waiting 741`. `mix lagrange.loop status --json` did not finish in 590 s, because the same withdraw runs on `status` and `inbox` (`coding-loop/FR-504`). No item named either.

## What Changes

- **A decided answer with no delivery is an alert (`coding-loop/FR-2155`).** The health pass raises one orchestrator item `answer:undelivered:ROOT` when a decided ask of ROOT has had no delivery started for over `undelivered_minutes` (default 15) since its decision. The item names the count, the oldest run, and whether a watch ticks for ROOT: a fresh tick row with the cause of its waiting work, a stale one with its last tick, or none ("no watch has ticked for ROOT"). It resolves when no such answer is left.
- **A slow watch tick is an alert that names its hottest frame (`coding-loop/FR-2156`).** The watch keeps the length and hot frames of its last ticks in its tick row. The health pass raises one orchestrator item `watch:slow:ROOT` when each of the last `slow_ticks` (default 3) ticks took over `tick_budget_seconds` (default 30), naming the tick lengths and the hottest frame with its share. The stale `watch:ROOT` finding names the last tick's length and hottest frame when the row holds them.

## Non-Goals

- Making withdraw or any tick phase faster; the alert names the frame, a change fixes it.
- Starting a missing watch; the item says which watch is missing.
- Alerting unanswered asks; `asks:ROOT` does.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-2155` and `coding-loop/FR-2156`.

## Metric

- Time from a decided answer with no delivery to an alert naming it: days on 217 before 2026-12-07 (no alert at all). Target under 20 minutes.
- Time from the third slow tick to an item naming its frame: none before. Target one health pass.

## Impact

- `lagrange_loop`: `Lagrange.Loop.HealthPass` (two findings and the tick row's new fields), `mix lagrange.loop watch` (`watch_ticks/4` passes the tick's length and hot frames to `HealthPass.ticked/4`).
- No resource or migration: the tick row is a settings value.
