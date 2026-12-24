## 1. The budget at converge (`deployment/FR-378`)

- [ ] 1.1 Read the dev loop host's memory, cores, `max_connections`, {tier: standard}
  `shared_buffers`, heavy seats and serve rows read-only, and record them
  as MEASURED in design D2. Verify: D2 names each figure and the command
  that read it.
  {no-behavior: a measurement}
- [ ] 1.2 Write `deployment/FR-378/S1` to `S3` first in {tier: standard}
  `packages/lagrange_host/test/loop_budget_test.exs`; red on `main`, where
  nothing refuses. Then add `LagrangeHost.LoopBudget` and the role
  defaults, call it from the inventory's loop rows check and from the
  loop host play's preflight, and write the budget file, by design D1 to
  D3. Verify: the file passes, and `host_inventory_test.exs` still
  passes. Oracle: S1 fails when memory counts the seats' `MemoryHigh`
  instead of the declared need; S3 fails when the connection row is
  recounted instead of read from `LoopConnections.budget/1`.

## 2. Admission by need (`testing/FR-1252`)

- [ ] 2.1 Write `testing/FR-1252/S1` and `S2` first in {tier: standard}
  `packages/gatehouse/test/gatehouse/heavy_run_need_test.exs` with a stub
  probe, then add `--need`, the budget file read and the admission
  predicate to `Gatehouse.HeavyRun`, by design D4. Verify: the file
  passes, and `heavy_run_test.exs` and `heavy_run_turns_test.exs` still
  pass. Oracle: S2 fails when the queue admits the first run that fits
  instead of the head.

## 3. The preflight waits (`testing/FR-1253`)

- [x] 3.1 Write `testing/FR-1253/S1` and `S2` first in
  `packages/lagrange_kernel/test/mix/tasks/lagrange_db_preflight_need_test.exs`
  with a stub probe, then add `--need` and `--deadline` to `mix
  lagrange.db.preflight`, by design D5. Verify: the file passes, and the
  task's existing tests still pass. Oracle: S2 fails when the holders are
  not grouped by `application_name`.

## 4. Close

- [ ] 4.1 Run `mix precommit`, `openspec validate {tier: standard}
  budget-host-resources-at-converge --strict`, `mix
  gatehouse.openspec.ids` and `mix gatehouse.openspec.check`. Done when
  all are green.
  {no-behavior: a gate run}
- [ ] 4.2 A week after the host converges on this change, count host {tier: standard}
  prepush reds whose cause is a short resource, and runs that waited for
  one and then passed. Record them as MEASURED in
  `docs/agents/measurements.md`. Done when both are recorded against the
  Metric.
  {no-behavior: a measurement}
