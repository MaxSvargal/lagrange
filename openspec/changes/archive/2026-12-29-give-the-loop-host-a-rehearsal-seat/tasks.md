## 1. The rehearsal seat (`deployment/FR-9356` to `deployment/FR-9359`)

- [x] 1.1 Write `deployment/FR-9356/S1` to `deployment/FR-9359/S1` in `packages/lagrange_host/test/loop_host_rehearsal_seat_test.exs`, a local play of `rehearsal_seat.yml` against stub root tools, then `files/lagrange-rehearsal-seat` (present and absent), `tasks/rehearsal_seat.yml`, the defaults and the include in `tasks/main.yml`. Fault-injection plan: drop `prjquota` from the fstab line (caught by FR-9356/S1); compare the quota limit in gigabytes instead of KiB so every converge sets it again (caught by FR-9356/S2); skip the memory cap assertion (caught by FR-9357/S2); leave the fstab line on absent (caught by FR-9359/S1). {tokens: 60000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH=../../deps mix test --include local_play test/loop_host_rehearsal_seat_test.exs`.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-rehearsal-seat:85 -- the quota limit compared in gigabytes instead of KiB, so every converge sets it again
  Caught-by: packages/lagrange_host/test/loop_host_rehearsal_seat_test.exs:168 -- "a converge right after a converge changes nothing"

## 2. Gates and the host

- [x] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate give-the-loop-host-a-rehearsal-seat --strict`. Verify each exits 0. {tokens: 10000} {tier: gate}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
- [x] 2.2 {needs: host 178} {no-behavior: a converge} Set `lagrange_loop_rehearsal: present` in 178's inventory and run, as admin@178 with sudo, `mix host.converge --host 178 --tags rehearsal_seat` twice; the second reports `changed=0`. {after: 1.1} {tokens: 5000} {tier: mechanical} {no-behavior: moved to verify-finished-changes-on-their-hosts}
