## 1. Write hold

- [x] 1.1 Write `hosting/FR-1958/S1` and `S2` first in `packages/lagrange_hosting/test/lagrange/hosting/write_hold_test.exs`. Then add the `Lagrange.Hosting.WriteHold` resource, its migration and `hold/2`, `release/1`, `held?/1`, as in design D2. Verify the file passes. {tokens: 20000}
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/write_hold.ex -- hold/2 stopped clearing an expired row first
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/write_hold_test.exs -- "hosting/FR-1958/S2 a second hold is refused and an expired one is not"
  The per-node cache is the ETS table `Lagrange.Hosting.WriteHold.Cache`, owned by a process under the hosting extension. Without the table, `held?/1` reads the row each time.

## 2. Rewind

- [x] 2.1 Write `hosting/FR-1957/S1` to `S3` and `hosting/FR-1959/S1` first in `packages/lagrange_hosting/test/lagrange/hosting/store_rewind_test.exs`, on the test kit's store. Then add `StoreSnapshots.rewind/2` and a restore into a named database in `DataStore.Dump`, as in design D1 and D3. Verify the file and the existing store snapshot tests pass. {tokens: 40000}
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/data_store/rewind.ex -- run/5 stopped dropping the scratch database after the restore
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/store_rewind_test.exs -- "hosting/FR-1957/S1 inserts, updates and deletes come back"
  D1 step 5 uses no `dblink` or COPY between databases. Rows are read from the scratch database as `row_to_json`, compared in Elixir, and written back in one transaction on the store: `TRUNCATE` of the named tables, then `INSERT ... OVERRIDING SYSTEM VALUE SELECT * FROM json_populate_recordset(NULL::<table>, $1)`. A failure rolls back and returns `{:rewind_failed, _}`. The restore into a named database is `DataStore.restore/3` with the scratch database's name, so `DataStore.Dump` gained only a public `verify/2`, and the file is checked before the scratch database is created. The database half lives in `Lagrange.Hosting.DataStore.Rewind`, which keeps `StoreSnapshots` under the package's 400-line ceiling. `StoreSnapshots` keeps the ledger order, and the `[:lagrange, :hosting, :rewind, :stop]` event is declared in `Lagrange.Hosting.Telemetry`. `WriteHold` is reached as `Lagrange.Hosting.Actor.platform/0` through `OperatorAccess`, the same as `WorkspaceHome`, so the package's unauthorized-call row does not grow.
  Not covered: a free-space check before the scratch restore, generated columns, a `TRUNCATE` refused by foreign keys from tables that were not named (it rolls back), memory for large tables, and scratch names in the ReapStorage inventory.
