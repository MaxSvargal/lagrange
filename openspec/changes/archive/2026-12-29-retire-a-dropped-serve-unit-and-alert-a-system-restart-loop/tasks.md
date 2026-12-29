## 1. The dropped row's unit (`deployment/FR-2628`)

- [x] 1.1 Write `deployment/FR-2628/S1` and `S2` first in `packages/lagrange_host/test/lagrange_serve_units_script_test.exs` over a temporary unit directory and a logging systemctl stub; red on the base, which has no script. Then add `files/lagrange-serve-units` and its task in `tasks/main.yml` with no `when` (design D1, D2). {tokens: 30000} {tier: standard}
  Verify: `MIX_DEPS_PATH=../../deps mix test test/lagrange_serve_units_script_test.exs` in packages/lagrange_host, 5 passed.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-serve-units -- the `rm -f -- "$path"` line replaced by a no-op.
  Caught-by: packages/lagrange_host/test/lagrange_serve_units_script_test.exs -- deployment/FR-2628/S1 (the unit file still existed).

## 2. The restart alert for a system unit (`deployment/FR-2629`)

- [x] 2.1 Write `deployment/FR-2629/S1` first in `packages/lagrange_host/test/loop_host_health_system_restarts_test.exs` over systemctl and journalctl stubs, and `S2` in `packages/lagrange_loop/test/lagrange/loop/health_pass/restarts_and_idle_test.exs`; both red on the base. Then add `sysrestarts()` and its `restarts-system.txt` to `files/lagrange-health-units` and the system act to `health_pass/units.ex` (design D3); add the file to the `deployment/FR-1616/S1` list. {tokens: 30000} {tier: standard}
  Verify: `MIX_DEPS_PATH=../../deps mix test test/loop_host_health_system_restarts_test.exs test/loop_host_health_test.exs` in packages/lagrange_host, passed (the `:linux_host` test excluded on the Mac); `mix test test/lagrange/loop/health_pass/restarts_and_idle_test.exs` in packages/lagrange_loop, 4 passed.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-health-units -- the `write system restarts sysrestarts` line removed; packages/lagrange_loop/lib/lagrange/loop/health_pass/units.ex -- the `journal("system", unit)` clause removed.
  Caught-by: packages/lagrange_host/test/loop_host_health_system_restarts_test.exs -- deployment/FR-2629/S1 (no `restarts-system.txt`).
  Caught-by: packages/lagrange_loop/test/lagrange/loop/health_pass/restarts_and_idle_test.exs -- deployment/FR-2629/S2 (the act named `--user`).

## 3. Gates and the host

- [x] 3.1 {no-behavior: gate runs and a converge} Run `openspec validate retire-a-dropped-serve-unit-and-alert-a-system-restart-loop --strict`, `mix gatehouse.openspec.ids` and `mix openspec.check`; converge the `loop_host` role on 178, then verify `systemctl status lagrange-console-serve.service` reports the unit not found, the converge output names `retired /etc/systemd/system/lagrange-console-serve.service`, and a second converge retires nothing. {tokens: 5000} {tier: gate} {no-behavior: moved to verify-finished-changes-on-their-hosts}
