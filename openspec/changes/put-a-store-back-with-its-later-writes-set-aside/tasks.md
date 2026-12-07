## 1. Write hold

- [x] 1.1 Write `hosting/FR-1958/S1` and `S2` first in `packages/lagrange_hosting/test/lagrange/hosting/write_hold_test.exs`. Then add the `Lagrange.Hosting.WriteHold` resource, its migration and `hold/2`, `release/1`, `held?/1`, as in design D2. Verify the file passes. {tokens: 20000}
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/write_hold.ex -- hold/2 stopped clearing an expired row first
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/write_hold_test.exs -- "hosting/FR-1958/S2 a second hold is refused and an expired one is not"
  The per-node cache is the ETS table `Lagrange.Hosting.WriteHold.Cache`, owned by a process under the hosting extension. Without the table, `held?/1` reads the row each time.

## 2. Rewind

- [ ] 2.1 Write `hosting/FR-1957/S1` to `S3` and `hosting/FR-1959/S1` first in `packages/lagrange_hosting/test/lagrange/hosting/store_rewind_test.exs`, on the test kit's store. Then add `StoreSnapshots.rewind/2` and a restore into a named database in `DataStore.Dump`, as in design D1 and D3. Verify the file and the existing store snapshot tests pass. {tokens: 40000}
