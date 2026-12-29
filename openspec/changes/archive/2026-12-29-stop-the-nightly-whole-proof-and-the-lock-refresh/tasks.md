## 1. Turn the timers off

- [x] 1.1 Rewrite `deployment/FR-295/S3` in `packages/lagrange_host/test/loop_host_green_proof_test.exs`: the default converge writes the service and no timer, a set schedule writes and links it, an empty one removes it. Then change role `loop_host`: `tasks/green_full.yml` writes the timer and its link only on a set `lagrange_loop_green_full_schedule`, else removes both and stops the timer; `defaults/main.yml` sets the schedule empty; `priv/bin/probe-loop.sh` reports the `proof` row ok without a timer. Oracle: the old default links the timer and fails S3. {tokens: 30000}
  Verify: `packages/lagrange_host/test/loop_host_green_proof_test.exs`, `host_converge_loop_probe_test.exs` and `host_probe_loop_rows_test.exs` green on a lane-gate seat.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml -- the old default schedule `*-*-* 03:00:00`, which writes and links the timer on every converge
  Caught-by: packages/lagrange_host/test/loop_host_green_proof_test.exs:412 -- "the converge writes the service without a timer, and the service proves a tip once"
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/green_full.yml -- without the removal task an empty schedule leaves the timer a set one wrote
  Caught-by: packages/lagrange_host/test/loop_host_green_proof_test.exs:442 -- "a set schedule writes and enables the timer, and an empty one removes it"
- [x] 1.2 Stop installing `lagrange-deps-refresh`: remove its unit templates and `lagrange_loop_deps_refresh_schedule`; `tasks/deps_refresh.yml` removes the helper's units and stops its timer on every account, `tasks/checkouts.yml` removes the installed helper, the molecule verify asserts both are absent. The script and `test/loop_host_deps_refresh_test.exs` stay. {tokens: 20000} {no-behavior: removal; the molecule verify asserts the absence}
  Verify: `git grep -n lagrange_loop_deps_refresh -- packages` finds nothing.

## 2. Gates

- [x] 2.1 `mix openspec.check` clean and one lane-gate precommit green; converge 178 and check `systemctl --user list-timers` of the gate account names neither timer. {tokens: 5000} {no-behavior: gate runs; no logic} {tier: gate} {no-behavior: moved to verify-finished-changes-on-their-hosts}
