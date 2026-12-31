# Close inbox items whose cause is gone

## Why
On 31.12.2026 the loop store of host 178 held open items nothing could act on: 45 alerts for failed `session-N.scope` units, one per session; 91 Lagrange and 19 RESHER `failed` items that closed only at an archive; 32 `harness:delivery:` and `harness:finish:` alerts; 27 `oom_killed` items. The family of a unit left a login's scope out (`packages/lagrange_loop/lib/lagrange/loop/health_pass/units.ex:365`), and the 48 hours did not reach `oom_killed` (`packages/lagrange_loop/lib/lagrange/loop/inbox.ex:28`).

## What Changes
- The failed `session-N.scope` units of a scope are one family and one alert.
- A `failed`, `harness:delivery:` or `harness:finish:` item closes like a `run_ended` one: after a later run, answer or landing of its change, or at its archive.
- An `oom_killed` item expires after 48 hours.

## Non-Goals
- `lane_land`, `lane_failed`, `lane_cut` and `handback` items stay: unlanded work may stand behind them.
- No new pass and no second mechanism.

## Capabilities
### Modified Capabilities
- `coding-loop`: `coding-loop/FR-12431`, `coding-loop/FR-10303`.

## Impact
`Lagrange.Loop.Inbox`, `Lagrange.Loop.HealthPass.Units`. The first health pass cleans the backlog; open alerts keyed by one session close there and one family alert replaces them.

## Metric
| metric | now | target | where read |
|---|---|---|---|
| open_undecided_inbox_items | the counts above | none of these classes older than its cause | `mix lagrange.loop inbox` on host 178 |
