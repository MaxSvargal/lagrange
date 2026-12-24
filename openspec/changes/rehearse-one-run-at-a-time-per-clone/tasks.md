## 1. One rehearsal at a time per clone (`coding-loop/FR-1912`)

- [ ] 1.1 Write `coding-loop/FR-1912/S1` first in `packages/lagrange_host/test/loop_host_rehearse_test.exs`: two runs of two lanes started at once on one clone, with a fake `mix` that notes an overlap when the other run is busy; red on the base, where both run in the clone together. Then take the flock in the unit's script of `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-rehearse`. Fault-injection plan: drop the flock (caught by FR-1912/S1, the overlap file and the waiting-line count); write the waiting line on every run (caught by FR-1912/S1, exactly one log waits). {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_rehearse_test.exs` green (run on 178).
- [ ] 1.2 Write `coding-loop/FR-1994/S1` and `S2` first in `packages/lagrange_host/test/loop_host_rehearse_test.exs`, red on the base. Then in `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-rehearse` trap `TERM`, `INT` and `HUP` in the waiter to `systemctl --user stop` its unit, and run the unit's work after the flock under `timeout "${REHEARSE_MAX_SECS:-3600}"`, writing the timeout line on exit 124. Fault-injection plan: drop the trap (caught by FR-1994/S1, the second run never takes the lock); count the lock wait toward the bound (caught by FR-1994/S2 run with a held lock first). {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_rehearse_test.exs` green (run on 178).

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `MIX_ENV=test mix compile --warnings-as-errors`, `mix openspec.check` and the 178 `step:affected` gate. Verify each exits 0. {tokens: 10000} {tier: standard}
