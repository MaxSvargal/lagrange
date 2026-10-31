## Why

A production reading of the maintenance sweeps needs a database query today: the storage-reclaim pass and the run-history compaction pass emit telemetry and log nothing. The compaction event also carries no event count, so a product's telemetry handler could not state one.

## What Changes

- Each storage-reap pass logs one info line with its counts, including the ledger rows still outstanding when the pass ends. `reap_storage/1`'s counts gain `outstanding`.
- Each compaction pass logs one info line with the runs archived and their event count. The `[:lagrange, :engine, :run_history, :compacted]` event gains an `events` measurement.

## Non-Goals

Production switches and provisioning (`deployment/FR-074`) stay in the product. Reading production stays with the operator.

## Capabilities

### Modified Capabilities

- `deployment`: `deployment/FR-092`.
