## Why

See design.md, `## Evidence`. Twelve runs died in phase `boot` one after another and no item told anyone.

## What Changes

- `coding-loop/FR-12293`: runs that die in `boot` on one cause are one critical item for the orchestrator within a tick, and the watch spends one probe run per tick on them until a run gets past `boot`.

## Capabilities

### Modified Capabilities
- `coding-loop`

## Impact

`packages/lagrange_loop` (`Lagrange.Loop.BootDeaths`, new; `Lagrange.Loop.Watch`; `Lagrange.Loop.Store.Item`).
