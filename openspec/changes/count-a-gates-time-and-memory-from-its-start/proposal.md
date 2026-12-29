## Why

A gate that only waits still holds what a working gate needs. With `--wait` a heavy gate takes its seat, then queues for the heavy run (`deployment/FR-560`). It promises its peak memory and cost before its `mix gatehouse.heavy` child is admitted, so `growth_due` (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1754`) counts memory nobody uses. A run cut at its wall does not say how long it waited and how long it worked. A platform prepush starts its next heavy step while a product run queues.

## What Changes

- **`deployment/FR-12258`: a waiting run promises nothing.** A heavy gate records its cost and peak memory as admitted when its heavy run starts, not when it queues.
- **`deployment/FR-12259`: the wall counts from admission, and a cut run says both times.** The end line names the seconds waited and the seconds worked.
- **`coding-loop/FR-12298`: a platform gate gives way to a waiting product run.** A full check of the platform starts no new heavy step while a product's run is queued on the same host. A step already running ends normally.

## Non-Goals

- The fallback slots of a loop host: `keep-loop-vms-out-of-the-fallback-slots` holds them.
- The start order of the watch: `send-a-gate-to-a-fallback-host-and-start-product-first` holds it (`coding-loop/FR-10186`).
- A new setting or environment variable, a second queue, stopping a running step.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-12258` and `deployment/FR-12259` (added).
- `coding-loop`: `coding-loop/FR-12298` (added).

## Impact

- `packages/lagrange_host`: `lagrange-lane-gate` (`admit`, `growth_due`, `heavy_wait`, `watch_client`, `wall_end`).
- `packages/gatehouse`: `Gatehouse.HeavyRun.Queue` (the order of queued runs).

## Metric

Check host 130, 2026-12-25 15:19 MSK: 3 of 6 build slots held by VMs that only waited, 18.2 GB counted as still due to them; target 0 slots and 0 GB. Falsified if a queued run still appears under `admitted/`.
