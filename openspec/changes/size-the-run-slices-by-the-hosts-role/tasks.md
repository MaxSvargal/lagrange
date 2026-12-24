## 1. Ceilings by kind (target: lagrange-runs.slice high events on 178 under 100 a day)

- [ ] 1.1 Write `deployment/FR-1588/S1` first in `packages/lagrange_host/test/host_fleet_derive_test.exs` (the derived `role`), then S1 to S3 in `packages/lagrange_host/test/loop_host_slice_kind_test.exs` as a local play rendering the two slice files, in the way of `packages/lagrange_host/test/loop_host_check_hosts_test.exs`. S1 is red on the base, which renders 40% on a check host. Then add `role` to `LagrangeHost.Fleet.derive/2`, `lagrange_loop_host_kind`, its assert and the four lookups of design D1 and D2. Oracle: a lookup keyed on the fleet role and not on `lagrange_loop_host_kind` ignores a hand `check` on a host without a fleet. {tokens: 30000} {tier: standard}
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml -- swap the loop and check values of `lagrange_loop_runs_memory_high`; S1 and S2 fail.
  Fault-injection plan: packages/lagrange_host/lib/lagrange_host/fleet.ex -- leave `role` out of the derived map; S1 renders the loop values.

## 2. Gates and measurement

- [ ] 2.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate size-the-run-slices-by-the-hosts-role --strict` and one 178 lane gate with the `:local_play` tier. Verify each exits 0. {after: 1.1} {no-behavior: gate runs} {tokens: 8000} {tier: standard}
- [ ] 2.2 {needs: host 178} After a person converges 178 with 1.1 and drops the hand ceilings from its inventory, record MEASURED in design.md the daily `high` events of `lagrange-runs.slice` and the swap in use at 23:00 for one week, against 6722 and 7.8 GB. {after: 2.1} {no-behavior: a measurement} {tokens: 4000} {tier: standard}
