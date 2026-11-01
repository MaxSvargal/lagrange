## Why

A performance review for Reelsberry found five platform paths whose cost grows
with the wrong thing: asset size, turns in a tool loop, or tenants with nothing
to do. A product notices as a run that starts without its assets, a model bill
with no prompt caching, a loop that dies on one 429, and a database doing
per-tenant work each minute for tenants that are idle. Each one is small to fix
and each was read in the code.

## What Changes

- **Assets stream to the run's directory.** `Objects.get` buffers an object and
  checks 25 MB afterwards, so a larger asset costs its memory, is refused, and the
  run starts without it. Materialization uses `stream_to` and skips files already
  there.
- **The `:api` loop caches its prompt.** It marks cache breakpoints, so a long loop
  does not resend its history at full price.
- **The `:api` loop survives a transient refusal.** A 429, a 529 or a slow first
  byte is retried before the stream starts.
- **An image a tool returns reaches the model.** Today it is encoded and then
  dropped by a text-only join.
- **Sweeps cost what they find.** The four per-minute triggers and the reconcile
  worker stop querying once per tenant.
- **One model call makes one metering insert.** Its units are enqueued together, and
  a refused unit still becomes its own gap.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `assets`: materialization streams (`assets/FR-024`).
- `model-access`: prompt caching, retry, images (`model-access/FR-060` to `FR-062`).
- `engine`: sweeps (`engine/FR-546`).
- `metering`: one insert per call (`metering/FR-039`).

## Non-Goals

- **Not the `Edit` truncation.** That data-loss fix is on `lane/edit-whole-file`.
- **Not run-history compaction or tenant page reads.** Compaction is off unless
  configured and a tenant page repeats reads, but neither cost has been measured.
- **Not the Oban grace period.** `Lagrange.Platform.Drain` already waits and hands
  jobs back, so the review's concern about Oban's default does not hold.
- **Not the `:api` history rewrite.** It is real but modest, and it waits for a
  measurement.

## Impact

- `packages/lagrange_storage/lib/lagrange/assets/materialization.ex`
- `packages/lagrange_model_access/lib/lagrange/model_access/api.ex`, `api/tools.ex`,
  `api/provider/anthropic.ex`
- `packages/lagrange_engine/lib/lagrange/engine/run/lifecycle.ex`, `engine/gate.ex`,
  `workers/run_reconcile_worker.ex`
- `packages/lagrange_kernel/lib/lagrange/metering/metering.ex`,
  `packages/lagrange_model_access/lib/lagrange/model_access/consumption.ex`

## Consumers

one (incubating)
