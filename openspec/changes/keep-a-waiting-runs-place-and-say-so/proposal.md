## Why

See design.md, `## Evidence`. A loop's gate waited 66 minutes for a check seat while later runs took it, and the inbox called the loop silent.

## What Changes

- `deployment/FR-12262`: a run of `lagrange-mix` that finds no seat keeps its place in the seat queue between its polls.
- `coding-loop/FR-12302`: the runner records when a gate begins to wait for a check seat and when it stops.
- `coding-loop/FR-12303`: the inbox, the health pass and the vitals name such a loop as waiting, not as silent.
- `coding-loop/FR-12304`: the wall bound of a delivery and the bound of a silent run do not count the wait.
- `coding-loop/FR-12305`: a live fix run of a train review ends as `stale` once main lost what it repairs.

## Capabilities

### Modified Capabilities
- `deployment`
- `coding-loop`

## Impact

`packages/lagrange_host` (`lagrange-lane-gate`, `lagrange-mix`). Unticketed attached claims now yield to a waiting `lagrange-mix` run that came first, as they already yield to a queued detached run.

`packages/lagrange_loop`: a delivery unit's `RuntimeMaxSec` is twice the wall bound, which `scr/001-a-delivery-unit-outlives-its-wall-bound.md` asks of `coding-loop/FR-1976`.
