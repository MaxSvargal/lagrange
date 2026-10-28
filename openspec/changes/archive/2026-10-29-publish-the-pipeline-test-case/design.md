## Context

`case.ex` wraps the module in `if Mix.env() == :test`; `gatehouse.api`
snapshots the dev build, so the module is invisible to it either way.

## Decisions

- **Snapshot the test-only module from the test build.** Alternative: move
  the module out of the `Mix.env()` guard. Rejected: it would ship ExUnit
  case code in a production release.
- Public tier on `bind/2` and `script/2` too: the case is unusable without them.

## Reuse record

- `gatehouse.api --write`: reused; it gains a way to include test-only
  modules if it has none (checked in task 1.1).
- `Lagrange.Engine.Test`: reused unchanged.

## Enforcement

`gatehouse.api` raises on a dropped snapshot row not named under
`### Breaking` (`lib/mix/tasks/gatehouse.api.ex:33-37`).

## Open Questions

- Whether `gatehouse.api` can already snapshot a `Mix.env() == :test`
  module; task 1.1 finds out before choosing.
