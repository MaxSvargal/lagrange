## 1. Behaviour

- [x] 1.1 Write `testing/FR-9175/S1` and `S2` in `packages/lagrange_test_kit/test/lagrange_test_kit/database_reap_test.exs`, then the run lock in `clone/5` and `drop_dead_runs/3` in `packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex`. Fault-injection plan: drop the lock check in `drop_unheld/2`; S1 fails. {tokens: 40000} {tier: standard}
  Verify: `mix test test/lagrange_test_kit/database_reap_test.exs` in `packages/lagrange_test_kit` green.
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex -- `drop_unheld/2` dropped without taking the run lock
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/database_reap_test.exs:44 -- "keeps its databases while it holds its lock or a connection"
- [x] 1.2 Write `deployment/FR-9182/S1` and `S2` in `packages/lagrange_host/test/loop_host_lane_gate_files_test.exs`, then the fail-closed exit of the files filter in `lagrange-lane-gate`. Fault-injection plan: exit with the runs' status instead of the filter's; S1 fails. {tokens: 30000} {tier: standard}
  Verify: `mix test test/loop_host_lane_gate_files_test.exs` in `packages/lagrange_host` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- the files run exited with the runs' status instead of the filter's; second: the filter read no `Result:` summary of Elixir 1.20
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_files_test.exs:171 -- "a run with no summary or no test run fails though mix exits 0"

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate keep-a-live-run-database-and-fail-a-files-run-with-no-tests --strict`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: gate}
