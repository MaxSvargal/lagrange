## Why

A product node at rest exports about 717K spans a day against a 20M a
month plan: the trace budget runs out on work nobody looks at. Almost all
of it is background polling (fast queries with no parent span) and
sub-hourly cron jobs, each a trace of its own, every beat.

## What Changes

- New `Lagrange.Tracing.Sampler`, an OpenTelemetry sampler a product
  names in its `:opentelemetry` config:
  - a query span faster than a threshold (default 10 ms) with no parent is
    dropped; a slow or failed one is kept. Two opt-in tiers drop more: fast
    `begin`/`commit` under a parent, or every fast query;
  - the root of a job whose worker is on an Oban crontab firing more than
    once an hour is kept for one trace id in N (default 20); a kept root
    and its children carry `SampleRate` so the backend can re-weight
    counts;
  - everything else follows `parent_based(always_on)`: a request, a
    user-triggered job, and every span under a kept parent stay.
- `Lagrange.Tracing` tags a failed query with `error.type` and a
  transaction query with `db.operation.name` before the span is sampled,
  and reads each Oban instance's crontab as it starts.
- `Lagrange.Tracing.Egress` lets `SampleRate` through.

## Non-Goals

- Tail sampling, a collector, or any exporter-endpoint change.
- Editing a product: wiring the sampler and a `host.name` resource
  attribute is the product's config change, given in design.md.
- Delaying, batching or dropping any work to save telemetry. Only spans
  are sampled; every job and query still runs.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `observability`: adds `FR-010`, which spans a node keeps.

## Impact

- `packages/lagrange_engine/lib/lagrange/tracing/sampler.ex` (new),
  `packages/lagrange_engine/lib/lagrange/tracing.ex`,
  `packages/lagrange_engine/lib/lagrange/tracing/egress.ex`.
- No new dependency. A product that does not name the sampler is
  unchanged.

## Consumers

- `packages/lagrange_engine/lib/lagrange/tracing.ex`: Axonn, whose
  production nodes export through `Lagrange.Tracing.Egress` and run the
  crontab (gateway heartbeat, stager, pruners) that makes the idle volume.
- Reelsberry, and every generated app: each calls
  `Lagrange.Tracing.attach/0` and runs the same Oban crontab plugins.

Cost: one sampler module and two telemetry handlers in `lagrange_engine`;
one `persistent_term` read per job root.

Escape hatch: a product leaves `sampler:` out of its `:opentelemetry`
config, or names its own, and gets the SDK default.
