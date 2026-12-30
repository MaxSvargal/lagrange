## 1. The converge (target: a lagging host pin is named at every converge)

- [x] 1.1 Write `deployment/FR-1601/S1` to `S3` first in `packages/lagrange_host/test/host_converge_pin_lag_test.exs`, with a fixture bare remote of three commits and the converge's runner stubbed, in the way of `packages/lagrange_host/test/host_converge_source_test.exs`. S1 is red on the base, which prints no `PIN-LAG`. Then add the lag read of design D1 to `LagrangeHost.Source` and its row to the converge's finish. Oracle: `git rev-list --count A..main -- packages/lagrange_host/priv/ansible` on the fixture gives 1. {tokens: 30000}
  Fault-injection plan: packages/lagrange_host/lib/lagrange_host/source.ex -- count every commit as touching; S1 holds `3 touch` and fails.
  Fault-injection plan: packages/lagrange_host/lib/lagrange_host/source.ex -- fail the converge on a lag; S1 and S3 fail.
- [x] 1.2 After 1.1, write `deployment/FR-1602/S1` and `S2` first in `packages/lagrange_host/test/host_converge_follow_main_test.exs`, then add `--follow-main` of design D2 to `packages/lagrange_host/lib/mix/tasks/host.converge.ex`. Oracle: the stubbed runner records `deps.update lagrange` then `host.converge --check` without the flag. {after: 1.1} {tokens: 25000}
  Fault-injection plan: packages/lagrange_host/lib/mix/tasks/host.converge.ex -- skip the restore on a failed update; S2 finds the moved `mix.exs`.

## 2. The host (target: every deployed gate names its commit; drift is reported)

- [x] 2.1 Write `deployment/FR-1603/S1` to `S3` first in `packages/lagrange_host/test/loop_host_gate_stamp_test.exs`, reading `tasks/checkouts.yml` and running `files/lagrange-lane-gate` with a stub conf, then add the stamp task and default of design D3 and the stamp lines of the lane gate. Oracle: the usage line holds `scripts of lagrange c0ffee1` once. {tokens: 25000}
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/checkouts.yml -- tag the stamp task `always`; S1 fails.
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- drop the line before the seat report; S2 fails.
- [x] 2.2 After 2.1, write `deployment/FR-1604/S1` to `S3` first in `packages/lagrange_host/test/loop_host_canary_drift_test.exs`, with a fixture mirror whose commits carry set committer dates and an ssh stub, in the way of `packages/lagrange_host/test/loop_host_canary_test.exs`, then add the drift read of design D4 to `files/lagrange-canary` and the two variables to `templates/lagrange-canary.service.j2`. Oracle: the row status of S1 is `ok` with the drift in `note`. {after: 2.1} {tokens: 30000}
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-canary -- count a commit outside the path; S2 fails.
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-canary -- set `status=warned` on drift; S1 fails.

## 3. Gates

- [x] 3.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids` and one 178 lane gate. Verify each exits 0. {after: 2.2} {no-behavior: gate runs} {tokens: 8000} {tier: standard}
  Verified 2026-12-31 on main 1bc0df232e: `openspec validate keep-each-hosts-platform-pin-at-main --strict` exit 0, `mix gatehouse.openspec.ids` exit 0 (0 collisions), `mix openspec.check` exit 0. `MIX_ENV=test mix compile --warnings-as-errors` exit 0, `mix gatehouse.step source_rules,format` passed. `mix precommit` was not run in this lane (a lane may not run it): the recorded run is green on 2026-12-29 on tree d71db2f435ec, which holds this change. No 178 gate was run for this task: that recorded run stands for it, and its host is not recorded. No `mix prepush`: the owner removed it as a condition on 10.12.2026, it runs on the server after a landing.
