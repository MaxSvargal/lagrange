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
`loop.hold/<id>`, `loop.ask/<id>`, `loop.item/<id>`,
`loop.task_run/<id>`, `land.entry/<repo>/<branch>` and
`seat.median/<kind>`. A change carries its tasks ticked of total from
`tasks.md` and who approved it from the `Approved-By` trailer of its
approve commit (`person`, `orchestrator` or `runner`). An item carries
its kind and its `addressee`, the field `decide.ex` already checks
before an orchestrator answers. A land entry is read from
`land/queue/*.json` and, for the entry being landed, from the lander
lock's heartbeat, which names its step and the step's start. A seat
median is the median of the last 5 green rows of that kind in
`seat-history.tsv`, the figure the seat already prints as an ETA. A subject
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
Overview and Machines to every source topic and `observe:state:loop.*`
and `observe:state:land.*`, Waiting to `loop.hold`, `loop.ask` and
`loop.item`, Changes to `openspec.change`, Gates and Spend to the event
topic.

Grouping (`monitoring-console/FR-001`, `FR-008`). Every running thing
names its host and its actor: a task run its loop's repository, a gate
run the lane or loop of its `gate_step` events, a subagent the
orchestrator session of its usage events
(`record-agent-work-in-one-event-shape`), from its first usage event to
its final message, and a deploy the `lagrange_host` deployer. The page
joins them to `Source` by host name, so one Mac shows its orchestrator
and its local loop as two groups. An actor's group lists its 5
soonest-ending runs and folds the rest under their count. CPU busy is
`1 - idle / total` of the source's CPU time over all cores. An expected end is the start plus
the `seat.median` of the same kind on that host; without one there is
no expected end.

Who can answer (`FR-002`) is the item's `addressee`; holds and asks
the steward or an orchestrator may lift count as orchestrator, a change
request, an escalated item, a credential and a production deploy as
person. Lists page with `Ash.Query.page/2` keyset pages of 25.

Schedule (`FR-003`) is computed in the LiveView from the change
subjects and their turn events. Each repository's ratio is the sum of
actual over estimated tokens of its archived changes, and its pace the
tokens per change per day of its turn events over the last 14 days. A
change starts at its first turn, or, not started, at the latest
forecast end of its dependencies, and its tokens left divided by the
pace give its days left. The critical path walks back from the latest
end through the dependency that ends last. Ready means every dependency
is archived or verified. The schedule is an ECharts `custom` series,
one bar and one elbow link per dependency, with a zoomed time axis; a
flow view of status counts over the range is the same data as a
`sankey`. Estimate against actual is a log-log `scatter`.

Project scope (`FR-010`) is one assign set from the header and kept in
the operator's session. Every page query filters by the repository of
its rows; an actor serving several repositories keeps its row with the
filtered runs, and an account limit is read unfiltered.

Gate economics (`FR-004`) sums wall seconds per step from `gate_step`
events, saved time from the median of a step's own runs times its
cached and unaffected runs, and sole catches from runs where it was the
only failed step. CPU seconds come from `testing/FR-1388`
(`record-each-gate-steps-cpu-time`) and peak memory from
`testing/FR-1310`; until a run records them they read `not collected`.

Metrics (`FR-009`) is a catalog module in the app naming each figure,
its area and the event kind, metric name or state subject that holds
it; the page counts its records in the range with one grouped query
per table. A message updates the assign it names; a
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

On a loop host the console is the `lagrange` repository row's `serve:`
staging instead (task 4.3): the loop builds `apps/lagrange_console` with
`mix release` (`loop: [staging: [release:]]`, `coding-loop/FR-398`) and
`lagrange-serve` installs it behind the host's Caddy, migrating with
`LagrangeConsole.Release.migrate()`. The `console` role stays for a
dedicated host. Both write the same names: `PHX_HOST`, `PORT`,
`PHX_PORT` (the public port, default 443), `DATABASE_URL`,
`SECRET_KEY_BASE` and the platform's prod variables. The release carries
the harness setting the engine's boot check needs but turns off the model
guard and sends mail to the log: the console starts no agent turn and
sends no mail. Operators take invite and reset links from the operator
command, which prints them, so the Swoosh Logger adapter stays in prod.
The release carries no `opentelemetry_exporter`, so it sets
`traces_exporter: :none` and its log holds no exporter warning every
five seconds.

The row is `lagrange`, and `/etc/lagrange` and `/var/lib/lagrange` are the
platform's, so the row sets `serve.name: lagrange-console` (task 4.4):
the staging's account, `/opt`, `/etc` and `/var/lib` paths, unit, Caddy
site, database and the `lagrange-serve` argument all take the serve name,
which defaults to the row name. `LoopRows` refuses a serve name, given or
defaulted, that names a directory the host roles own under `/etc` or
`/var/lib`. The lagrange watch deploys it (`staging: [host:, release:]`,
`coding-loop/FR-398`) as the loop owner, whose sudoers entry covers every
serve name; the steward's `deploy` (`Staging.from_verdict`) runs only a
`deploy:` argv, so the policy needs no deploy row for it.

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
- `record-agent-work-in-one-event-shape` (approved): its subagent usage
  events are the subagents on Machines and the Overview.
- `size-local-gate-slots-by-measured-peak` (approved): `testing/FR-1310`
  records each run's peak memory, shown on Gates.
- `record-each-gate-steps-cpu-time` (draft): `testing/FR-1388`, the CPU
  seconds per step on Gates; the page works without it.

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
