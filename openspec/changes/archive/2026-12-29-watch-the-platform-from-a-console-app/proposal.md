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
  changes with their status, tasks and approver, the open holds, asks
  and items with who can answer them, the running task runs, the land
  queue with the lander's step, and the median run time per kind, as
  state rows into the event log the observe agent already forwards; a
  gate run is already an event.
- **A console app, `apps/lagrange_console`** (`monitoring-console/FR-001`
  to `FR-010`), a Phoenix LiveView app in this repository, on the
  `product` layer under the key `console`, deployed to the dev server
  by a `lagrange_host` role. Its pages:
  - Overview: what runs now per loop and orchestrator, a timeline
    with expected ends, the land queue and deploys, and the waits
    (`FR-008`).
  - Machines: a tab per source with its CPU, memory, disk and network
    over time, and its loops, orchestrators, seat and deployer with
    the work of each (`FR-001`).
  - Waiting: how many wait, of which kind, which only a person can
    answer and how long they wait; charts above a paged list
    (`FR-002`).
  - Changes: every change on a schedule after its dependencies, with
    estimated and actual tokens, a forecast end from measured cost,
    the critical path, tasks, approver and what blocks it (`FR-003`).
  - Gates: what each step costs (wall, share, CPU, memory) and what it
    alone catches (`FR-004`).
  - Spend: tokens and dollars per account, change and day, with limits
    (`FR-005`).
  - Every chart reads a range at the resolution the storage gives,
    updates live and switches between the forms that fit (`FR-006`).
  - Metrics: every figure the platform records and when it last did
    (`FR-009`).
  - A header switch narrows every page to one project (`FR-010`).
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

- `monitoring-console`: the operator console app, `FR-001` to `FR-010`.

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
