## Context

See proposal.md, "Why". The ingest takes OTLP JSON for `metrics` and
`logs` under a source's token (`observability/FR-015`). The machine agent
buffers and sends in order (`observability/FR-016`). Batches expire after
7 days, and minute and hour rollups fold the metrics
(`keep-machine-records-in-day-partitions-and-rollups`). Events become
rows in `keep-events-as-rows-with-one-agent-per-machine`. The console
keeps no tables and reads the observability resources.

## Goals / Non-Goals

Goals:
- One push path from every product node, built from parts the node
  already has.
- A bounded cost per node.
- Pages that answer "what is wrong and where" before showing raw series.

Non-goals (design level):
- No per-call GenServer latency through `:sys` or tracing. The reductions
  and mailbox tops, together with the spans, cover it at no tracing cost.
  Live tracing is v2.
- No raw span storage.

## Decisions

### D1. The node pushes through the agent's sender, as a source of kind `app`

The node reporter reuses `Lagrange.Observability.Agent`'s buffer, its
sender and its config keys (`url`, `token`, `state`). The buffer
directory defaults to `$RELEASE_TMP/observe`.

Alternatives:
- A Prometheus scrape. Rejected: it is a new service, and the console
  could not reach nodes behind NAT.
- An OTel collector. Rejected: it is a new service.
- Writing straight into the console's database. Rejected: that crosses
  trust and breaks with one database per product.

The serve role enrolls the row's release once through `observe.converge`
and writes `LAGRANGE_OBSERVE_URL` and `LAGRANGE_OBSERVE_TOKEN` into its
`serve.env`.

### D2. Minute metrics are the rollups the node already folds

`RollupReporter` already folds every `Telemetry.Metrics` metric per
minute with buckets. At each flush it also hands the finished minute to
the node reporter, which encodes it as OTLP: sums as `sum`, distributions
as `histogram` with the same bounds. The metric list gains:
- the VM's GC, reductions, IO, ports, atoms and ETS;
- Oban's job stop and exception, by queue and worker;
- LiveView's mount and handle_event.

The VM gauges every 10 s come from `:erlang.statistics/1`,
`:erlang.memory/0`, `:erlang.system_info/1` and
`:scheduler.get_sample/0` diffs. They are sent as gauges, not rolled up.

### D3. Processes and supervision: a minute scan, the system monitor and a logger filter

- **Process tops.** A minute scan over `Process.list/0` reads
  `:erlang.process_info/2` with `[:memory, :reductions,
  :message_queue_len, :registered_name, :current_function,
  :initial_call]` and the label from `:proc_lib`. It keeps three
  top-10s with a heap of 10, so it never sorts the whole list.
  Not yet measured: task 2.1 measures the scan at 30k processes against
  the 1% bound.
- **System monitor.** `:erlang.system_monitor/2` is owned by one
  process. A product that already sets one keeps it: the reporter logs
  once and skips that part.
- **Supervision.** Restarts and crashes come from `:logger` reports with
  the domain `[:otp, :sasl]` (`supervisor_report`, `crash_report`),
  read by the same handler as the logs (D4). The reason class is the
  exception module, or the atom or tag of an exit; arguments are
  dropped.

### D4. One `:logger` handler, with fingerprint and counts at the node

The handler's `log/2` runs in the caller, so it only counts and
enqueues into an ETS table; one process drains the table every second.

The fingerprint is a SHA-1 of the module plus the message after these
replacements:
- numbers become `N`;
- UUIDs and hex runs of 8 characters or more become `H`;
- quoted values become `Q`.

For a crash, the fingerprint is the exception module plus the top frame
instead.

Redaction runs at the node:
1. the fixed patterns of `observability/FR-035`;
2. then a product redactor configured as
   `config :lagrange_observability, :log_redactor, {M, :f}`.

The redaction never runs at the console.

Counts per fingerprint and level are minute counters, sent as metrics
`lagrange.log.records` and `lagrange.log.bytes` with attributes `level`,
`module` and `fingerprint`. Fingerprints are bounded at 500 per node a
minute, and the rest fold into `fingerprint=other`. This bound keeps
cardinality finite.

### D5. Spans: an OTel span processor before the sampler's drop

The processor is registered on the SDK's tracer provider as a processor
ahead of the batch exporter. Its `on_end` sees every span, the dropped
ones included, because the drop of `observability/FR-010` happens in the
exporter's filter, not at the start of the span.

The processor:
- aggregates count, errors, a histogram and self time per name, with
  self time computed from children by parent id within a 30-second
  window;
- keeps a top 3 per name, plus a ring of the children of open roots.

Exemplars are sent as OTLP `traces` with only the exemplar spans.

Alternative: aggregate at the console from exported spans. Rejected: it
would see only the spans that were sampled in.

### D6. Database sampling on one node per cluster

The elected node is the holder of a `:global` lock named
`{:lagrange_observe_db, repo}`. When the cluster is one node, that node
holds it.

The queries:
- `pg_stat_activity` grouped by state, and the oldest `xact_start`;
- `pg_locks` where `not granted`;
- `pg_stat_database` for the current database;
- `pg_database_size`;
- `pg_stat_user_tables` with the top 10 by `pg_total_relation_size`;
- `pg_stat_statements` top 20 by `total_exec_time`, when it is installed.

They run in a read-only transaction with `SET LOCAL statement_timeout =
'2s'`. Pool queue time comes from Ecto's `queue_time` measurement, which
`Telemetry` already lists.

### D7. Problems are rules evaluated at read time over the last minutes

The console keeps no state. A rule is a pure function over the minute
series of its window. A problem fires if the rule held in any of the
last 5 minutes, and "since" is the first minute of its current run.

| Rule | Fires when | Severity |
|---|---|---|
| error share | 5xx plus exceptions over 5% of requests in 5 min, at least 20 requests | failing |
| latency regression | p95 over 15 min is at least 2× the same hours of the previous 7 days, at least 100 requests | degraded |
| node silent | no batch for 3 min from a node seen in the last hour | failing |
| memory | BEAM total over 85% of the host's memory, or growing in a straight line for 30 min | degraded |
| limits | atoms, processes or ports over 80% of their limit | degraded |
| mailbox | a process mailbox over 10,000 | degraded |
| restart storm | 10 or more restarts of one child in 5 min | failing |
| new issue | an issue first seen in the last 60 min | degraded |
| pool queue | pool queue p95 over 50 ms in 5 min | degraded |
| long transaction | oldest transaction over 10 min | degraded |
| deadlocks | any deadlock in 15 min | degraded |
| connections | over 80% of `max_connections` | degraded |
| noisy log | an info or debug fingerprint over 10% of bytes in 1 h | info |

The thresholds are module attributes of the rule module, one place.
Their enforcement is the console's `problems_test.exs`, one scenario per
rule.

### D8. Issues are a resource folded by the ingest

`Lagrange.Observability.Issue` uses the identity `[service, fingerprint]`
and these attributes:
- `first_seen`, `last_seen`, `count` and `hourly` (a map of hour to
  count, kept to the last 7 days);
- `nodes` and `releases`, each capped at 20;
- `first_release`;
- `latest`, a map holding the record.

The ingest upserts the issue in the same transaction as the batch. A
daily `prune` destroys issues last seen over 90 days ago. Its policy
lets operators read and the ingest write, like `Batch`.

## Reuse record

| Candidate | Found at | Adopted? |
|---|---|---|
| `Lagrange.Observability.Agent` buffer and sender | `packages/lagrange_observability/lib/lagrange/observability/agent.ex` | yes, D1 |
| `RollupReporter` minute folding with buckets | `rollup_reporter.ex` | yes, D2 |
| `Lagrange.Observability.Telemetry` metric list | `telemetry.ex` | yes, extended in D2 |
| `Agent.Sampler` host and run-queue gauges | `agent/sampler.ex` | yes, for the VM part of D2 |
| `QueueDepth` Oban counts | `queue_depth.ex` | yes, as is |
| OTel SDK and `opentelemetry_ecto`/`_oban`/`_ash` | `packages/lagrange_engine/mix.exs` | yes, D5 adds a processor |
| The ingest and its OTLP decoder | `ingest.ex`, `otlp.ex` | yes, a `traces` route added |
| `phoenix_live_dashboard` | a dependency of the admin kit | no: it is a node-local page, not a pushed record |
| `recon` | not a dependency | no: `:erlang.process_info/2` and a heap of 10 do the top lists |
| `telemetry_poller` | a dependency | yes, for the VM gauges' cadence |
| Sentry or AppSignal SDKs | none | no: a new service, owner's non-goal |

## Risks / Trade-offs

- [A product logs a secret in a shape the patterns miss] → Its own
  redactor runs at the node. Only warnings and above leave the node by
  default, and only operators read the console.
- [Fingerprint cardinality explodes on messages with free text] → A cap
  of 500 a node a minute, and the rest go to `other`. Log volume shows
  the `other` share, and a large one is itself a sign to fix the logs.
- [The span processor costs time on the hot path] → `on_end` updates
  ETS counters only. Self time and exemplars are computed in the
  drainer.
- [The system monitor is taken by a product] → That part is skipped,
  with one warning.
- [The DB sample adds load] → Six small catalog queries a minute on one
  node, with a 2 s timeout.

## Migration Plan

1. Land the producer parts with the reporter off when no URL is set, so
   no node changes behaviour.
2. Converge the dev server: the serve rows get their observe env, and
   the console and RESHER staging report.
3. Land the pages.

Rollback: unset the URL in the row's env and restart. The `Issue` table
stays empty.

## Open Questions

- Whether `pg_stat_statements` is preloaded on the dev server's cluster.
  If it is not, the page names it. Adding the extension is a host role
  change outside this change.
