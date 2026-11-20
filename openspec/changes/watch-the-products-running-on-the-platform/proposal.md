## Why

The console shows the platform's own work (machines, loops, gates,
spend), but nothing about the products running on it. On 2026-11-20 the
owner asked for the console to also watch those products: their runtime
metrics and clusters, every error and warning, their logs and databases.
It should highlight problems and show the hot paths, plus the speed and
efficiency of processes, supervisors, GenServers and spans. Everything
available should be connected, but shown in a balanced, ready-to-read
form, with metrics on the logs themselves, so the logs can be tuned for
efficiency, debugging and management. They limited this round to
read-only dashboards; actions and recommendations come as proposals for
v2 (translated from Russian; the repository holds English only).

Today each product node already measures most of this. The measurements
just stay on the node:

- `Lagrange.Observability.RollupReporter` folds every `Telemetry.Metrics`
  metric per minute, histogram buckets included, into the node's own
  `Rollup` rows (`packages/lagrange_observability/lib/lagrange/observability/rollup_reporter.ex:1`).
- `Lagrange.Observability.Telemetry` lists Phoenix, VM and repo metrics
  (`packages/lagrange_observability/lib/lagrange/observability/telemetry.ex:34`).
- `lagrange_engine` traces Ash, Ecto and Oban through OpenTelemetry,
  sampled by `observability/FR-010`.

Nothing reaches the console. Logs, crashes, supervisor restarts,
process hot spots and Postgres statistics are measured nowhere.

## What Changes

This builds on the console app and its pages of
`watch-the-platform-from-a-console-app` (`monitoring-console/FR-001` to
`FR-010`) and on the event rows and the one agent per machine of
`keep-events-as-rows-with-one-agent-per-machine` (`observability/FR-029`
to `FR-032`).

- **A product node reports its runtime** (`observability/FR-033`). When a
  node has an observe URL and token, it ships to the console:
  - its minute rollups as OTLP metrics;
  - its VM gauges every 10 s;
  - one resource identity: service, node, environment, release.

  The agent's buffer carries it through an outage.
- **Processes and supervision** (`observability/FR-034`). Each minute the
  node reports:
  - the top processes by memory, reductions and mailbox;
  - the VM's long-GC, long-schedule, large-heap and busy-port monitor
    events;
  - every supervisor restart and crash, named by supervisor and child.

  Each kind is capped per minute, with the rest counted.
- **Logs and errors** (`observability/FR-035`, `FR-038`):
  - Warnings and above are forwarded with a fingerprint, redacted and
    truncated. The first records of each fingerprint go whole, the rest
    are counted.
  - Every level's records and bytes are counted per fingerprint, which
    gives the metrics on logs.
  - Errors are folded into issues, one per fingerprint, with first and
    last seen, rate, nodes and release.
- **Hot paths** (`observability/FR-036`). Every span is counted per name
  before sampling: rate, errors, duration histogram and self time. The
  slowest spans and every failed root span travel as exemplars, each
  with its child spans.
- **Databases** (`observability/FR-037`). One node per cluster samples
  its Postgres each minute:
  - connections by state;
  - the longest transaction and waiting locks;
  - commits, rollbacks, deadlocks and the cache hit ratio;
  - sizes, and the largest tables with their dead rows;
  - the top statements from `pg_stat_statements`, when it is installed.

  The repo pool's queue time is also reported.
- **Console pages, read only** (`monitoring-console/FR-014` to `FR-020`):
  - Apps: one card per product cluster, health first.
  - Node: the BEAM, its processes, supervision and jobs.
  - Hot paths: where the time goes, with exemplar waterfalls.
  - Database.
  - Errors and Logs.
  - Log volume.
  - Problems: fixed rules that flag what is wrong, each linking to its
    evidence.
- **Hosting wires it**. `lagrange_host`'s serve role enrolls each served
  release as a source of kind `app` and writes its observe URL and token
  into the row's environment. The dev server's console and RESHER
  staging report first.

## Non-Goals

- Any action from the console: changing a log level, killing or tracing
  a process, explaining a query, restarting. These are proposed for v2
  in `act-on-what-the-runtime-dashboards-show`.
- Recommendations and alert delivery for problems. Problems are listed,
  not sent.
- Full trace storage, a trace search or a span store. Only aggregates
  and exemplars are kept.
- Profiling: flame graphs, eprof or fprof.
- Grafana, Prometheus, Loki, Sentry or any new service.
- Logs below warning forwarded as records. They are counted only.
- Tenant-facing pages.

## Metric

- Time from an exception on a product node to its issue on the Errors
  page: target under 15 s.
- Reporter overhead on a node at rest: under 1% of one scheduler and
  under 64 KB of payload a minute.
- Places a person opens to see a product's runtime: from none to one.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `observability`: adds `observability/FR-033` to `FR-038`.
- `monitoring-console`: adds `monitoring-console/FR-014` to `FR-020`,
  beside `FR-001` to `FR-013` of the changes this one depends on.

## Impact

- `packages/lagrange_observability`:
  - a node reporter beside `RollupReporter`;
  - a log handler;
  - a span aggregator;
  - a Postgres sampler;
  - the ingest's `traces` route;
  - the `Issue` resource and its fold.
- `apps/lagrange_console`: seven pages.
- `packages/lagrange_host`: the serve role's source enrollment and the
  observe environment of each row.
- Configuration: `LAGRANGE_OBSERVE_URL`, `LAGRANGE_OBSERVE_TOKEN` (already
  config keys) and a new `LAGRANGE_OBSERVE_LOG_LEVEL`.

## Consumers

- `apps/lagrange_console`, the console app, runs the reporter on itself
  and reads every product's records.
- RESHER's staging release on the dev server (`resher` serve row) reports
  to that console.
- Cost: one supervised reporter per node, one `:logger` handler, one span
  processor and a minute query to Postgres on one node per cluster.
- Escape hatch: a product leaves `LAGRANGE_OBSERVE_URL` unset and nothing
  starts. It can also set a lower tier in `config :lagrange_observability,
  Lagrange.Observability.NodeReporter, parts: [...]`.
