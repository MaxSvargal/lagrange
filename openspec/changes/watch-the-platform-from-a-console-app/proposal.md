## Why

The owner asked on 2026-11-18 for one dashboard over the platform:
the loop and its tasks, OpenSpec changes, connected hosts with the work
and load on each (loops, local harness, gate and check runs), what
waits on a person, and every metric already collected. They decided
(translated from Russian; the repository holds English only):

> "Lagrange should first give all the information headless, as a
> module of the platform, hardware included, and pass it to LiveView:
> a separate app. Grafana with Prometheus looks heavy for now; we can
> cover all of it ourselves."

Today the facts are spread over five places: `mix lagrange.loop
metrics` prints the loop's figures, `mix gatehouse.openspec.roadmap`
the changes, `gatehouse/events.jsonl` the gate verdicts, the admin
kit's observability page the node's own minute rollups
(`packages/lagrange_admin_kit/lib/lagrange_admin_web/live/observability_live.ex:1`), and host load
nowhere. The platform draws no pages (`move-the-pages-out-of-the-platform`),
so the page is an app on top of the headless records of
`report-every-machine-in-one-shape` and
`keep-machine-records-in-day-partitions-and-rollups`.

## What Changes

- **Loop hosts report their work as state** (`observability/FR-022`).
  A loop reporter in `lagrange_loop` writes each minute the open
  changes with their status, the open holds and asks, and the running
  task runs as state rows into the event log the observe agent already
  forwards; a gate run is already an event.
- **A console app, `apps/lagrange_console`** (`monitoring-console/FR-001`
  to `FR-007`), a Phoenix LiveView app in this repository, on the
  `product` layer under the key `console`, deployed to the dev server
  by a `lagrange_host` role. Its pages:
  - Machines: every source, its status, load and what runs on it
    (`FR-001`).
  - Waiting: what waits on a person, oldest first (`FR-002`).
  - Changes: the OpenSpec flow by status, with time in status and what
    blocks each (`FR-003`).
  - Gates: runs, durations and failures per step (`FR-004`).
  - Spend: tokens and dollars per account, change and day, with limits
    (`FR-005`).
  - Every chart reads a range at the resolution the storage gives and
    updates live (`FR-006`).
  - Only operators sign in; the console adds no machine, it lists
    what the platform already knows (`FR-007`).

## Non-Goals

- Actions: pausing a loop, lifting a hold or answering an ask stay in
  the loop's commands and MCP. The console links to the command.
- Alert delivery: the existing `AlertRule` and `product-alert` do it.
- Grafana, Prometheus or any new service.
- Tenant-facing pages; a product draws its own.
- Moving the admin kit's observability page; it leaves with the kit.

## Metric

- Places a person opens to answer "what runs, what waits, what it
  costs": from five to one.
- Time from a gate verdict on a loop host to its row on the Gates
  page: target under 5 s.
- Machines page first paint at 20 sources: target under 300 ms.

## Capabilities

### New Capabilities

- `monitoring-console`: the operator console app, `FR-001` to `FR-007`.

### Modified Capabilities

- `observability`: adds `observability/FR-022`.

## Impact

- New `apps/lagrange_console` (Phoenix, LiveView, ECharts through one
  hook), its row under `product:` in `ops/layers.exs`, its release.
- `packages/lagrange_loop`: `Lagrange.Loop.StateReporter`.
- `packages/lagrange_host`: a `console` role with its unit and
  reverse-proxy site.

## Consumers

- The owner and Lagrange's orchestrator sessions, on the dev server.
- RESHER's operators: the same app pointed at RESHER's loop host.
