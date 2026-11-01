## Why

`api.snapshot` records modules and functions, while products also rely on telemetry events and mix tasks, which it doesn't record. A person running `mix lagrange.upgrade` cannot see what would break in their product until it fails to compile. A public function can be removed the same day it was deprecated.

Depends on: `state-the-public-surface`.

## What Changes

- **The snapshot holds events and tasks.** Rows of `event [...]` and `task lagrange.doctor` get the same breaking rules.
- **An upgrade shows what it would cost.** `mix lagrange.upgrade <ref> --dry-run` lists each dropped row the product names, with files and whether an upgrader covers it.
- **Removing a published row needs a window.** Either an upgrader rewrites it, or it has been `@deprecated` for 30 days.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: what the snapshot holds, upgrade impact, and the deprecation window.

## Impact

- `gatehouse`: `Gatehouse.Api`, its snapshot writer and `problems/…`.
- `lagrange_gen`: `mix lagrange.upgrade`.
- Each package's `api.snapshot` gains rows.

## Non-Goals

- SemVer tags or Hex publishing. The pin stays a commit.
- Changing the telemetry prefix or event names.
- Stating the surface, which `state-the-public-surface` does first.

## Consumers

- Reelsberry and Axonn, when they take a pin.
  Cost: nothing unless they use `--dry-run`, and fewer surprises.
  Escape hatch: not needed.
- Package authors.
  Cost: removing a public function takes an upgrader or 30 days.
  Escape hatch: an upgrader.
