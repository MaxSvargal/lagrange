## Context

See proposal.md, Why. After the two changes this one depends on, the
platform holds every machine's records headless:
`Lagrange.Observability.Source` and `Batch`, the per-minute `Rollup`
and `HourRollup` tiers read through `series/4`, `State` per subject
with its change events, and two PubSub topics. Gate verdicts and turns
reach it as envelope events forwarded from each host's
`gatehouse/events.jsonl`. What is missing is the loop's own state
(changes, holds, asks, task runs) on the wire, and a page.

`lagrange_web_kit` gives a product its `use LagrangeWeb, :live_view`,
layouts and error views. Operators sign in with a password and a
second factor through `Lagrange.Operators.Operator`
(`operators/FR-006`); the pages for it live in the admin kit today,
which moves to Axonn.

## Goals / Non-Goals

**Goals:** one place that answers what runs, where, with what load,
what waits on a person and what it costs; live; no new service.

**Non-Goals:** actions on the loop, alert delivery, tenant pages, a
query editor.

## Decisions

### D1. The console is a product app in this repository

`apps/lagrange_console` is a Phoenix app on the `product` layer under
the key `console` in `ops/layers.exs`. It depends on
`lagrange_observability`, `lagrange_kernel` (operators) and
`lagrange_web_kit` by path, and nothing in `packages/` names it, so
the platform still draws no pages. It reads the platform only through
public modules: `series/4`, the `Source`, `State` and event reads, and
the PubSub topics. It never reads the loop's own tables: a console on
the dev server sees a RESHER loop host the same way as Lagrange's,
through what the host reports.

Alternative: its own repository, as RESHER. Rejected for now: one
more repository to pin and land for one operator; switch when a second
team runs it apart from Lagrange's releases. Alternative: a package
under `packages/` that a host app mounts. Rejected: the owner's
2026-11-11 decision that the platform holds no pages.

### D2. Loop state arrives as state rows in the forwarded event log

A loop reporter in `lagrange_loop`, a child of the loop's supervisor,
runs each minute: it reads the open changes of each served repository
through `Gatehouse.OpenSpec.Roadmap` (as `mix gatehouse.openspec.roadmap
--json` does), and the open holds, asks and running task runs from the
loop's store, and appends one envelope row with `kind: "state"` per
subject to `gatehouse/events.jsonl`: `openspec.change/<repo>/<name>`,
`loop.hold/<id>`, `loop.ask/<id>`, `loop.task_run/<id>`. A subject
seen last minute and gone now is written once as `closed`. The observe
agent already forwards that file (`observability/FR-016`), and the
ingest maps a row with `lagrange.kind = "state"` to a state record
(`report-every-machine-in-one-shape`, design D2); `State.put` keeps
only changes (`observability/FR-020`), so a minute of unchanged reports
stores nothing.

`lagrange_loop` already depends on `gatehouse_openspec` at runtime;
`lagrange_observability` does not and gains no dependency. A host
without a loop has no reporter.

### D3. Pages are LiveViews over reads and topics

Each page mounts its reads and subscribes to its topics:
Machines to every source topic and `observe:state:loop.*`, Waiting to
`loop.hold` and `loop.ask`, Changes to `openspec.change`, Gates and
Spend to the event topic. A message updates the assign it names; a
page refreshes all its reads every 60 s as the fallback when PubSub
loses a message. Aggregates on Gates and Spend (median, p95, sums) are
SQL over the event table for the chosen range, not computed in the
LiveView.

### D4. Charts are ECharts through one hook

One `phx-hook="Chart"` takes an ECharts option map from the server
(`push_event` with series points and the resolution label) and appends
live points. ECharts 5 is vendored into `assets/vendor/` (one file,
Apache-2.0), no npm. Sparklines on Machines use the same hook with a
small preset.

### D5. Sign-in is the operator's

The console's router pipes every live session through an
`on_mount` that requires an actor matched by
`Lagrange.Resource.Checks.ActorIsOperator`; anyone else gets 403. The
sign-in page calls the operator's password and second-factor actions
(`operators/FR-006`, `FR-007` throttle and audit unchanged). The
console calls no write action of `Source`; machines arrive by converge
and orchestrator connection (`observability/FR-024`).

### D6. Deployment

A `console` role in `lagrange_host` installs the release as
`lagrange-console.service` behind the host's reverse proxy at
`console.<host>`, reading its secrets from the host's env file. It
runs on the dev server beside the platform it reads.

## Risks / Trade-offs

- [The console shows a loop host's state up to a minute late] → the
  page names each subject's last report time; gate events arrive in
  seconds.
- [A big repository has hundreds of open changes] → the reporter sends
  changes only, so steady state writes nothing; the first report of a
  fresh host is a burst of a few hundred records in one batch.
- [ECharts is 1 MB] → loaded once, cached; the pages without charts do
  not load it.

## Forward review

### Related changes

- `report-every-machine-in-one-shape`,
  `keep-machine-records-in-day-partitions-and-rollups` (drafts): the
  headless records this reads; depends on the second.
- `move-the-pages-out-of-the-platform` (approved): takes the admin
  kit, and its observability page, to Axonn; this console replaces
  that page for Lagrange's own operators.
- `report-cost-speed-and-quality-each-week` (approved): the weekly
  report's figures; Spend shows the same sums live and does not
  replace the report.
- `connect-the-orchestrator-to-its-loop-hosts` (approved): an
  orchestrator's view of its hosts over SSH and MCP; the console is a
  person's view of what they report.
- `notice-a-loop-host-idle-behind-asks` (approved): its stall alert is
  the overdue mark on Waiting, seen from the host.

### Options

Two-way door: an app in this repository can move to its own repository
with its history.

Criteria, in order: one place for the person; no new service; reuse
of the platform's web kit and operators.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| LiveView app in `apps/`, ECharts hook | app, 6 pages, role | same | LiveView chart code is ours | ~2,500 |
| Grafana on the platform's PostgreSQL | service, role, dashboards as JSON | dashboards per product | a second sign-in; loop state as SQL views | ~800 + role |
| Pages in a platform package | package, 6 pages | each product mounts | against the 2026-11-11 decision | ~2,500 |
| Choice: LiveView app in `apps/` | | | | |

Switch if: dashboards are asked for faster than one page a week; then
measure Grafana with a read-only role on the same database.

### Load and time budget

20 sources at 10 s: 2 batch messages a second to a Machines page,
each one assign update. A 30-day chart reads about 720 hour rows. The
reporter's steady state sends no state records; a fresh host about 300
once.

### Complexity

Pages O(rows shown). Gates and Spend aggregate in SQL over the range's
events, indexed by time.

### Resource bounds

One LiveView process per open page; no process per source. The
reporter is one process in the agent.

### Recursion and re-entry

The console's own requests are not reported by the agent; its BEAM
metrics go through the node's existing reporter.

### Failure and degraded mode

Platform database down: pages show their last values with a stale
mark. PubSub message lost: the 60 s refresh fills it. A loop host
silent: its subjects keep their last state, marked with its last
report time, and the source reads `offline`.

### Security and tenancy

Operator-only, with the operators' second factor and audit. No tenant
data: every read is of platform records. Tokens are shown once and
never logged. The app is served only behind the host's proxy over TLS.

### Public interface

New: the app and its routes, the loop reporter in `lagrange_loop`,
the `console` host role. No platform module changes its interface.

### Observability

Page mount time and chart update lag as `lagrange.console.*` through
the node's reporter.

### Second and third step

Actions on Waiting through the loop's MCP, once the console's audit
covers them. A RESHER deployment of the same app pointed at its loop
host.

## Reuse record

- `lagrange_web_kit`: adopted for live views, layouts and error views.
- `Lagrange.Operators.Operator`, `ActorIsOperator`: adopted for
  sign-in and authorization.
- `Lagrange.Observability.series/4`, `State`, `Source`, the topics:
  adopted; the console has no tables of its own.
- `Gatehouse.OpenSpec.Roadmap`: adopted by the reporter for change
  status and dependencies.
- The agent's event forwarder (`observability/FR-016`): adopted as the
  reporter's transport; no second sender.
- `LagrangeAdminWeb.ObservabilityLive`: not adopted; it leaves with the
  admin kit and reads node rollups only.
- `LagrangeWeb.Shell`: not adopted; a studio shell for tenants' apps,
  not an operator console.
- Grafana: not adopted (Options).
