## Why

See design.md, `## Evidence`. A loop's gate waited 66 minutes for a check seat while later runs took it, and the inbox called the loop silent.

## What Changes

- `deployment/FR-12262`: a run of `lagrange-mix` that finds no seat keeps its place in the seat queue between its polls.

## Capabilities

### Modified Capabilities
- `deployment`

## Impact

`packages/lagrange_host` (`lagrange-lane-gate`, `lagrange-mix`). Unticketed attached claims now yield to a waiting `lagrange-mix` run that came first, as they already yield to a queued detached run.
