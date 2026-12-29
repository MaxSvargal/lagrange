## Why

`packages/lagrange_loop/lib/lagrange/loop/load_admission.ex:54` took the stolen share off the load and left every core in the bound, so a host with half its cores stolen looked half as loaded. Nothing alerted on the steal itself: on 2026-12-29 at 17:50 the provider took 23% of the 64 cores of 178, after 9 to 14% on the days before, and the slow gates were blamed on our own load.

## What Changes

- **`testing/FR-12272`: a gate's verdict row holds `steal`**, the percent of the host's CPU time the provider took over the last ten minutes.
- **`coding-loop/FR-12422`: the health pass alerts on steal** over 15% for an hour. The one alert says it is the provider's and names the hours.
- **`coding-loop/FR-523` and `coding-loop/FR-673` (modified): a stolen core is no free one.** The load is held against the bound on the cores that are left.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-12272` (added).
- `coding-loop`: `coding-loop/FR-12422` (added), `coding-loop/FR-523` (modified).
- `loop-resources`: `coding-loop/FR-673` (modified).

## Non-Goals

- The admission of turns, gates and heavy runs (`testing/FR-9330`) and of lane-gate seats (`deployment/FR-538`): both already count a stolen core as busy.
- Any new value of a load, memory or seat limit.
- A steal reading of another host.

## Metric

`hours_of_provider_steal_named_by_an_alert`, baseline 0, target every hour over the bound on 178. Falsified if `sar -u` on 178 shows an hour over 15% steal in a longer stretch that no `steal:` alert names.

## Impact

- `packages/gatehouse`: `Gatehouse.Steal`, `Gatehouse.Verdicts`, `Gatehouse.Gates`, `Gatehouse.HeavyRun.Room`.
- `packages/lagrange_loop`: `Lagrange.Loop.HealthPass`, `Lagrange.Loop.LoadAdmission`, `Lagrange.Loop.Gate`.
