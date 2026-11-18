## Context

See proposal.md, Why. `lagrange_observability` is an extension
(`Lagrange.Observability.Kernel`) over the platform repo: it derives
metrics from declarations (`Metrics`, `Names`), aggregates them per
minute in ETS and writes `Lagrange.Observability.Rollup` rows
(`RollupReporter`), and keeps alerts and objectives. Everything it
measures happens inside the node that runs it. Nothing receives a
record from another machine.

`Lagrange.Extension` (`packages/lagrange_resource/lib/lagrange/extension.ex`)
already lets a package contribute `routes/0`, `children/1`,
`crontab/0`, `migrations_path/0` and `operator_commands/0`, which is
every hook this change needs.

## Goals / Non-Goals

**Goals:** one record shape for every machine and every platform fact;
a machine the platform does not run on can report with a token that can
do nothing else; one agent process per machine.

**Non-Goals:** storage tiers and reads (the storage change); pages
(the console change); a metrics query language.

## Decisions

### D1. Three kinds, one dimension set

Metric, event and state cover every record named in the owner's ask:
load and spend are metrics, a verdict or a hold placed is an event,
the open holds or a change's stage are state. State is never sampled;
the storage change derives its history from events. The dimension set
is the envelope's (`verification/FR-1127`) plus `source` and
`account`, so a gate verdict, a host sample and a turn's spend join
without guessing.

Alternative: a free tag map per record. Rejected: the weekly report of
`report-cost-speed-and-quality-each-week` already shows what joining
five shapes by time costs.

### D2. OTLP/HTTP JSON as the wire, decoded by the platform

OTLP is the format every OpenTelemetry SDK and the Collector send, and
the platform already exports traces with `opentelemetry_erlang`. JSON
needs no protobuf dependency: `Jason` decodes it, and the decoder keeps
only `resourceMetrics` gauges, sums and histograms and `resourceLogs`
records. Protobuf over HTTP can follow when a sender needs it.

Kinds map onto OTLP: a gauge, sum or histogram point is a metric; a
log record with `lagrange.kind = "state"` and a `lagrange.subject` is a
state; every other log record is an event. The sequence number is the
`X-Lagrange-Sequence` header; a sender that omits it (a stock
Collector) gets one assigned from the receive time, so its retries are
not deduplicated. The agent always sends it.

Alternatives: a Lagrange JSON format (a protocol to design, document
and give to third parties, and no existing sender); Prometheus scrape
(pull cannot reach a developer's machine behind NAT, and the owner
declined Prometheus).

### D3. The token is the source

The ingest takes the source from the token, never from the batch:
`Authorization: Bearer <token>`, hashed with SHA-256 and looked up in
`Source`. A batch that names another source in `host.name` or
`service.instance.id` keeps those as attributes and is still the
token's source.

No person enrolls a source: the platform enrolls the machines it
already knows, at the step where it learns of them. Converge
(`packages/lagrange_host`) calls `Source.enroll` for each host it
installs the `alerting` role on, with the inventory's name, owner and
kind, and writes the token into the host's env file for
`lagrange-observe.service`; a host already enrolled keeps its source
and token, and a host gone from the inventory is revoked at the next
converge. An orchestrator connecting to a loop host
(`connect-the-orchestrator-to-its-loop-hosts`) gets its machine's token
in the connection's answer and stores it in its state directory for the
agent its install task starts. The token is never printed, logged or
shown on a page.

### D4. Drop, count, keep

The allowlist is the semantic-convention attributes the platform reads
(`host.name`, `host.arch`, `os.type`, `cpu.logical_number`,
`system.filesystem.mountpoint`, `system.memory.state`, `process.pid`)
plus `lagrange.kind`, `lagrange.subject` and the dimension set. Anything else is dropped before the batch is
stored, and its count goes to `Batch.dropped_attributes` and the
source's `lagrange.ingest.dropped_attributes`. A log record's `body` is
kept only when it is a map; a string body is dropped and counted. This
follows the user rule: the sender is not refused for a defect the
platform can repair.

### D5. The agent is a Mix task with two loops

`mix lagrange.observe.agent --to URL` reads its token from
`LAGRANGE_OBSERVE_TOKEN` (never argv) and runs a sampler and a
forwarder under one supervisor. The sampler uses OTP `:os_mon`
(`cpu_sup:util/0`, `cpu_sup:avg1/0`, `memsup:get_system_memory_data/0`,
`disksup:get_disk_data/0`) on both systems, and
`:erlang.statistics(:run_queue)`. The forwarder keeps the byte offset of
`<git-common-dir>/gatehouse/events.jsonl` in its state file, so a
restart resumes after the last sent row. Unsent batches are files in
`$XDG_STATE_HOME/lagrange/observe/`, capped by count (default 8,640,
one day at 10 s), oldest removed first.

The `alerting` role installs it as `lagrange-observe.service` on a
host; on a Mac `mix gatehouse.seat.install` is not touched, and the
person runs the agent from a LaunchAgent the task prints with
`--launchd`.

## Risks / Trade-offs

- [`:os_mon` on macOS reports `cpu_sup:util/0` only with the `os_mon`
  port running] → the agent starts `:os_mon` itself and reports
  `null` for a reading the port does not give; test S1 runs on macOS.
- [A leaked token lets someone write fake load for one source] → it
  can write nothing else and read nothing; removing the host from the
  inventory or dropping the orchestrator's connection revokes it at the
  next converge, and the console shows a source's last batch time and dropped counts.
- [Sequence numbers reset when the agent's state is lost] → `seq` is
  the batch's creation time in Unix microseconds, raised by one when it
  would not exceed the last, so a fresh state never repeats an old
  number and a retry keeps its number. The storage change partitions
  batches by it.

## Forward review

### Related changes

- `record-agent-work-in-one-event-shape` (approved): defines the event
  envelope and writes `events.jsonl`. This change depends on it and
  forwards its rows unchanged.
- `route-heavy-runs-to-the-seat-that-finishes-first` (approved): a seat
  reports its own CPUs and load to the router. Not superseded: the
  router needs an answer in-process, now; this change keeps the history.
- `notice-a-loop-host-idle-behind-asks` (approved): detects idle load
  behind asks from the loop host. It can read the stored load once this
  lands; no dependency either way.
- `connect-the-orchestrator-to-its-loop-hosts` (approved): records a
  person's loop hosts for SSH and MCP. A source is a different record:
  a machine that reports, which may not run a loop.
- `keep-machine-records-in-day-partitions-and-rollups` and
  `watch-the-platform-from-a-console-app`: drafts written with this one;
  both depend on it.

### Options

One-way door: the wire format third parties send, and the stored
dimension set.

Criteria, in order: a machine without our code can report; no new
server service; the decoder stays small.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| OTLP/HTTP JSON, own decoder | decoder and plug | same | OTLP JSON is verbose (about 3x protobuf) | ~600 |
| Own JSON format | format, docs, agent | every third party writes a sender | a protocol nobody else speaks | ~400 |
| Prometheus pull + node_exporter | two services per host | scrape config per machine | cannot reach a NAT'd workstation | ~100 + roles |
| Choice: OTLP/HTTP JSON | | | | |

Switch if: OTLP JSON batches exceed 64 KB at 10 s for one host; then
accept `application/x-protobuf` beside JSON.

### Load and time budget

One host batch at 10 s holds about 12 data points, around 4 KB of OTLP
JSON. Twenty sources make 2 batches a second; one decode and one
insert each, well under 5 ms of a scheduler.

### Complexity

O(points) per batch; O(1) token lookup by the hash's unique index.

### Resource bounds

The agent: one supervisor, two processes, one HTTP connection, the
buffer capped by count. The platform: no process per source; the plug
runs in the request process. A crash of the agent leaves its buffer
files, which the next start sends.

### Recursion and re-entry

The agent's own sends are not measured as events. The ingest emits
`lagrange.ingest.*` metrics through the existing reporter, which never
posts to the ingest.

### Failure and degraded mode

Platform down: agents buffer a day and send in order. A source with a
bad clock: `received_at` is the platform's clock; the record's own
`timeUnixNano` is kept as reported.

### Security and tenancy

Write-only tokens, hashed at rest, passed in a header, read by the
agent from the environment. No tenant data: sources and batches are
platform records (`isolated?(false)` with a reason, as `Alert`). The
allowlist keeps paths, command lines and text off the wire's stored
form.

### Public interface

New: the ingest route `POST /observe/v1/metrics` and
`/observe/v1/logs` contributed by the extension, `mix
lagrange.observe.agent`, and the
`Source` and `Batch` resources. Nothing existing changes.

### Observability

`lagrange.ingest.batches`, `lagrange.ingest.dropped_attributes`,
`lagrange.ingest.unnamed` per source, and `lagrange.agent.dropped_batches`
from each agent. A source turning `offline` is an alert rule of the
existing `AlertRule` set.

### Second and third step

The storage change keeps and rolls up the batches; the console shows
them. Later, a product's own nodes can report through the same ingest
instead of only through `RollupReporter`.

## Reuse record

- `Lagrange.Extension` (`lagrange_resource`): adopted for the route,
  the agent's children and migrations.
- `Lagrange.Observability.Rollup`, `RollupReporter`: not changed here;
  the storage change extends `Rollup` with a `source`.
- `Gatehouse.HeavyRun.Seat.load/0` and the gate slot's memory reading
  (`packages/gatehouse/priv/mix/gate_slot.exs`): not adopted;
  `lagrange_observability` may not depend on gatehouse at runtime (a
  product has it in dev and test only), and `:os_mon` gives the same
  readings on both systems.
- `opentelemetry_erlang` (already a dependency): not adopted for the
  agent's metrics; its metrics SDK is experimental, and the agent sends
  a dozen gauges.
- `roles/alerting/files/product-alert`: not adopted; a Python checker
  of host rows, kept as it is; the agent runs beside it.
- `Lagrange.Loop.Store.Presence`: not merged; a presence is a running
  loop process, a source is the machine. The console joins them by
  host name.
