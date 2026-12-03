## 1. Weights (target: `cpu.pressure` of the owner's user manager on 217 under 10 while person sessions run)

- [ ] 1.1 Write `deployment/FR-1941/S1` to `S4` first in `packages/lagrange_host/test/loop_host_session_weight_test.exs` as a local play of `slices.yml` in the way of `packages/lagrange_host/test/loop_host_runs_slice_test.exs`, with `lagrange_loop_session_units` in the tmp dir, `lagrange_loop_session_passwd` a fixture passwd file in the tmp dir, and a stub `systemctl` that logs its argv. Then add the four defaults, `lagrange_loop_session_units` and `lagrange_loop_session_passwd` to `defaults/main.yml`, the assert of design D4, the session and manager templates and the tasks of D1 to D3 to `slices.yml` (SCR-001: per-account drop-ins, no template `user-.slice.d`, no owner override). Oracle: a template drop-in caps the sandbox account; S1 asserts no file for uid 996 nor under `user-.slice.d`. {tokens: 30000}
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/slices.yml -- write the drop-in for every passwd account; S1 fails on uid 996.
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/slices.yml -- drop the assert; S2 writes the files.
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/slices.yml -- skip the removal of stale drop-ins; S4 fails.

## 2. Gates and measurement

- [ ] 2.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate weigh-login-sessions-below-the-gate-units --strict` and one 217 lane gate. Verify each exits 0. {after: 1.1} {no-behavior: gate runs} {tokens: 8000}
- [ ] 2.2 {needs: host 217} After 217 converges with 1.1, read `systemctl show -p CPUWeight,CPUQuotaPerSecUSec,MemoryHigh` of each `user-<uid>.slice` and of the owner's `user@<uid>.service`, remove the runtime hotfix (its drop-ins under `/run/systemd/system.control/`, then `systemctl daemon-reload`; never `systemctl revert`, which also deletes the role's drop-ins), read them again, and record MEASURED in design.md with the owner's `cpu.pressure` under a person session's load. {after: 2.1} {no-behavior: a measurement} {tokens: 4000}
