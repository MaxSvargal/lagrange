## Why

The platform declares `hosting_reconcile: 1` in its own queues
(`platform_config.ex:57`) and runs its housekeeping there: both
`PasskeyChallengeExpiryWorker`s (accounts and operators), the API
idempotency-key prune (`api_idempotency_key.ex:66`) and the abandoned-asset
sweep (`assets/asset.ex:128`). Hosting is a product capability
(`platform/FR-034`), so Reelsberry, which hosts nothing, runs a queue named
for hosting; in axonn the same queue, at concurrency 1, also carries every
hosting reconcile, so expired passkey challenges wait behind sandbox sweeps.

Depends on: none.

## What Changes

- The platform declares `maintenance: 1` and moves the four workers there.
- `hosting_reconcile` leaves the platform's queue list; axonn already
  declares it (`config/config.exs:542`).
- The platform README (line 93) and `RunReconcileWorker`'s moduledoc stop
  citing `hosting_reconcile`.

## Non-Goals

- Moving hosting code out of axonn or into a package.
- Changing any worker's schedule, attempts or concurrency.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-071` (platform workers run on platform queues).

## Impact

`packages/lagrange_platform/lib/lagrange/platform_config.ex`, the four
worker sites, the README and `packages/lagrange_engine/lib/lagrange/engine/workers/run_reconcile_worker.ex`.
axonn's `hold-the-hosting-queue` makes the queue a capability-held one.

## Consumers

- axonn: `config/config.exs:538-542` declares the queues it runs.
- Reelsberry: runs the platform's queue list through `oban_config/2`.

Cost: one queue name.
Escape hatch: a product overrides the queue's limit in `oban_config/2`'s `queues:`.
