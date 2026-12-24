## 1. The marker

- [ ] 1.1 Write `coding-loop/FR-2119/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/live_check_marker_test.exs` over fixture changes; red while the marker is unknown. Then read the marker with the task ledger's reader and refuse by D1 in `mix openspec.check`. Verify the file. {tokens: 40000}
  Verify: `mix test packages/gatehouse_openspec/test/gatehouse/open_spec/live_check_marker_test.exs` passes; it holds `coding-loop/FR-2119/S1`, `S2` and `S3`.
  Fault-injection plan: the check accepts any `sql` text: S3 fails
  Caught-by plan: `live_check_marker_test.exs` S3

## 2. The read-only query

- [ ] 2.1 Write `coding-loop/FR-2120/S2` first in `packages/lagrange_host/test/mix/tasks/host_query_test.exs` against a fixture database in read-only mode; red while no task exists. Then add `mix host.query` by D2. Verify the file. {tokens: 40000} {tier: standard}
  Verify: `mix test packages/lagrange_host/test/mix/tasks/host_query_test.exs` passes; it holds `coding-loop/FR-2120/S2`.
  Fault-injection plan: host.query omits the read-only setting: S2 fails because the insert lands
  Caught-by plan: `host_query_test.exs` S2

## 3. The job

- [ ] 3.1 Write `coding-loop/FR-2120/S1`, `S3` and `coding-loop/FR-2121/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/live_checks_test.exs` with a stub host; red while no job exists. Then add `Lagrange.Loop.LiveChecks.tick/2`, the `live_checks` command and `live-checks.tsv` by D3 and D4. Verify the file. {after: 1.1, 2.1} {tokens: 70000} {tier: standard}
  Verify: `mix test packages/lagrange_loop/test/lagrange/loop/live_checks_test.exs` passes; it holds `coding-loop/FR-2120/S1`, `coding-loop/FR-2120/S3`, `coding-loop/FR-2121/S1`, `S2` and `S3`.
  Fault-injection plan: the job ticks the task on a pass: `coding-loop/FR-2121/S1` fails
  Caught-by plan: `live_checks_test.exs` `coding-loop/FR-2121/S1`
- [ ] 3.2 Add the nightly timer beside the deps-drift timer in the `loop_host` role; a second converge changes nothing. Verify with the role's converge test. {after: 3.1} {tokens: 15000}
  Fault-injection plan: the timer unit omits the command: the converge test fails
  Caught-by plan: the role's converge test

## 4. Axonn

- [ ] 4.1 {orchestrator: Axonn adoption after a pin bump} Follow-up Axonn task list: define `openspec/live-checks/` entries from `q22.sql`, `q24.sql` and `q26.sql` that would have closed `state-favicon-admin-and-legibility-rules` 1.2, and name them with `Live-check: axonn/<name>` on that task. Not part of this change's lane. {tokens: 20000}

## 5. Gates

- [ ] 5.1 Run `mix precommit`, `mix gatehouse.openspec.ids` and `mix openspec.check`. Verify each exits 0. {after: 3.2} {no-behavior: gate runs} {tokens: 8000} {tier: standard}
