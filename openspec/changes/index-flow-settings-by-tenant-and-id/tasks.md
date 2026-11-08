## 1. Index

- [x] 1.1 Write `flow_settings_index_test.exs` first; it is red on `main` (no index on `(tenant_id, id)`). Then add `custom_indexes` to `FlowSettings` and generate the migration with `mix ash.codegen index_flow_settings_by_tenant_and_id`. Verify `engine/FR-604/S1`. Oracle: asserting only that some index exists on the table passes on `main` through the unique index, so the test matches the key columns.
  Fault-injection: the resource declares `index([:tenant_id, :flow])`.
  Caught-by: `packages/lagrange_engine/test/lagrange/engine/flow_settings_index_test.exs:16` (no index on `(tenant_id, id)`).

## 2. Gates

- [x] 2.1 Run `mix precommit` and `mix openspec.check`.
