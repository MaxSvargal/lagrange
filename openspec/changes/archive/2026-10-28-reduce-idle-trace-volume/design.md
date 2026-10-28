## Context

The OpenTelemetry SDK fixes its sampler when the tracer server starts,
from `config :opentelemetry, sampler:`; a package cannot set it, so the
product names `Lagrange.Tracing.Sampler` there. `opentelemetry_ecto`
builds a query span after the query ran, with its start backdated, so the
sampler sees `total_time_microseconds`; it sets the error status only
after the span starts, so the sampler cannot see a failure unless the
attribute is added first. `opentelemetry_oban` gives a job span
`oban.job.worker`, and a job inserted with no trace context is a root.

Idle estimate for one Axonn production node (from the crontab and the
pollers in the product's config; Honeycomb was not queried):

| Source | Before (spans/day) | After |
|---|---|---|
| Parentless fast queries (stager, peers, pruner, Oban lifeline and sonar) | ~470K | ~0 |
| Sub-hourly cron jobs (7 every minute, 4 every 5 min, 4 every 15 min, AshOban schedulers; 20–40 spans each) | 240–450K | 12–23K |
| Gateway heartbeat (every 15 s, its own root) | 60–75K | 3–4K |
| Hourly and daily jobs, `/health`, rollups | ~10–15K | ~10–15K |
| Total | ~717K measured | ~25–40K |

Request and user-job traces are unchanged.

## Goals / Non-Goals

**Goals:** cut idle export by an order of magnitude without hiding a slow
or failed query, a request, or a job a person caused.

**Non-Goals:** tail sampling is out of scope. No product edits here.

## Decisions

### D1. One sampler, decided per span, delegating to parent-based

`Lagrange.Tracing.Sampler` implements `:otel_sampler`. A query span is
judged first (drop if fast, unfailed and parentless, or under a parent
when a tier asks), then a periodic job root, then everything goes to
`parent_based(root: always_on)`. Alternative: a span processor that drops
at end. Rejected: the span would still be built and recorded, and
`otel_span_processor` cannot un-sample a span its children already
inherited.

### D2. Default tier drops parentless queries only

The parentless tier removes the pollers' volume. Child queries stay by
default because a request's trace without its queries hides N+1s, which a
person feels. `ecto: :transaction` and `ecto: :all` are there for a
product that wants more savings.

### D3. Errors are visible to the sampler

`Lagrange.Tracing` attaches its own `handle_query/4` under
`OpentelemetryEcto`'s handler id. It adds `error.type` for a failed result
and `db.operation.name` for `begin`/`commit` through `opentelemetry_ecto`'s
`additional_attributes`, then calls `OpentelemetryEcto.handle_event/4`.
Alternative: forking `opentelemetry_ecto`. Rejected: more code to carry.

### D4. Periodic workers come from Oban's init telemetry

`[:oban, :supervisor, :init]` carries each instance's normalised `conf`.
`Sampler.periodic_workers/1` keeps the workers of crontab entries whose
minute field matches more than one minute (sub-hourly), in a
`persistent_term` set. Hourly and daily jobs stay fully traced.
Alternative: a worker list in config. Rejected: a second place to
update, and a package takes no rule as data.

### D5. Sampling by trace id, weight in tracestate

A root is kept when `rem(trace_id, N) == 0`: deterministic, and with
`Lagrange.Tracing.RunIds` uniform. The kept root carries `SampleRate`
and writes `lagrange=sr<N>` into tracestate; a child under it reads the
tracestate and carries `SampleRate` too, so Honeycomb's re-weighting works
on any span. A dropped root's children follow it out through
parent-based.

### D6. host.name is the product's

The SDK already sets `service.instance.id` from the node. `host.name`
must be read at boot, so it goes in the product's `runtime.exs`. Product
lines, applied after this branch merges:

`config/config.exs`, in `config :opentelemetry,`:

```elixir
  sampler: {Lagrange.Tracing.Sampler, %{}},
  resource: [
    service: %{name: "axonn", version: "0.1.0"},
    deployment: %{environment: to_string(config_env())}
  ]
```

`config/runtime.exs`, inside `if tracing? and config_env() != :test do`:

```elixir
  {:ok, host} = :inet.gethostname()
  config :opentelemetry, resource: [host: %{name: to_string(host)}]
```

The resource becomes a keyword list so `Config` deep-merges the runtime
entry instead of replacing the map; `otel_resource_app_env` reads both.

### Reuse record

- `otel_sampler_parent_based`: adopted as the fallback (D1).
- `otel_sampler_trace_id_ratio_based`: not adopted; it samples every
  root, and ratio is per trace, not per worker.
- `OpentelemetryEcto` `additional_attributes`: adopted (D3).
- Oban `[:oban, :supervisor, :init]` telemetry and
  `Oban.Cron.Expression.parse/1`: adopted (D4).
- `otel_resource_detector` (`otel_resource_app_env`,
  `otel_resource_env_var`): adopted for `host.name` (D6); no new detector.
- `Lagrange.Tracing.Egress` allow-list: extended by one name.

### Enforcement mechanism

`packages/lagrange_engine/test/promoted/reduce_idle_trace_volume/`
grades `observability/FR-010/S1` to `S4` on every suite run.

## Risks / Trade-offs

- `OpentelemetryEcto.handle_event/4` is `@doc false` → a version bump that
  changes it fails the promoted S1 test before release.
- A cron worker enqueued by a person with no trace context is sampled
  like its cron runs → only parentless roots are sampled; a job inserted
  from a request carries its trace and follows it.
- Head sampling drops a slow or failed periodic job 19 times in 20 →
  the failure still lands in Oban's job record and its error log; one
  run in 20 is traced in full, enough to see a recurring fault.
