Approved by the operator on 2026-11-25 ("apply all the optimizations", answering the tests-research-1126 findings).

## 1. The cut and the bound (`testing/FR-1508`)

- [x] 1.1 Write `testing/FR-1508/S1` and `S3` first in `packages/gatehouse/test/gatehouse/tests/machine_global_cut_test.exs` (`async: true`) with the fake table and recorded-durations project of `step_queue_test.exs`; S1 is red on the base, where the count is two. Then read the count from the table (design D1). Verify S1, S3, `step_queue_test.exs` and `small_item_merge_test.exs`. Oracle: a count read from `serial_partitions/1` alone passes S3 and fails S1. {tokens: 30000}
  Verified: 2026-11-25, S1 red on the base (two items), S1 and S3 pass; step_queue, small_item_merge and item_floor pass.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- `machine_global_partitions/2` answers the `serial_partitions/1` count alone
  Caught-by: packages/gatehouse/test/gatehouse/tests/machine_global_cut_test.exs -- "a table of four cuts a rank into four items"
- [x] 1.2 After 1.1, write `testing/FR-1508/S2` first in the same file; red while the queue starts every machine-global item a slot frees for. Then add the at-once bound (design D2). Verify S2 and the tests of 1.1. Oracle: a bound counted over all items, not machine-global ones, fails S2's start-on-end assertion. {tokens: 30000}
  Verified: 2026-11-25, S2 red before the bound (rank order and partition chains); S1 to S3, step_queue, small_item_merge, item_floor, risk_order, the admission tests and lane_partition_env pass.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- `startable?/2` counts every held lane, not the machine-global ones
  Caught-by: packages/gatehouse/test/gatehouse/tests/machine_global_cut_test.exs -- "no more items run at once than the table holds"

## 2. Axonn

- [x] 2.1 {no-behavior: product follow-up} After the pin carrying 1.2 lands in Axonn, open the Axonn task that deletes `Ops.Lanes.machine_global_lanes/2` and its tests. Verify the Axonn change names this change. {tokens: 5000} {tier: standard} {no-behavior: moved to adopt-finished-platform-changes-in-the-products}

## 3. Measure

- [x] 3.1 {no-behavior: measurement} After 2.1, read two full Axonn prepush logs on the 217 check host before (hosting-1125d, hosting-1125i) and two after: the machine-global span, the longest lane against the others' mean, and the step's wall time. Record them with `MEASURED <date>` in `docs/agents/measurements.md`. {tokens: 15000} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}

## 4. Gates

- [x] 4.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate split-the-machine-global-files-by-the-lane-table --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.