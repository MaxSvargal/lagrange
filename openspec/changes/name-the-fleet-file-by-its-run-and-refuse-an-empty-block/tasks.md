## 1. The file

- [ ] 1.1 Write `deployment/FR-1518/S1` to `S3` first in `packages/lagrange_host/test/host_fleet_vars_file_test.exs`, in the way of `host_fleet_converge_test.exs` (a runner stub that records the `-e @FILE` path and whether it exists). S1 is red on the base, whose name is `lagrange-fleet-<integer>.json`, and S3 is red because the base leaves the file. Then change `fleet_args/3` as design D1 and wrap the play call as design D2. Oracle: naming the file by `System.unique_integer` again but adding the pid still fails the 16 random characters of S1; dropping `:exclusive` fails S2. {tokens: 35000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/host_fleet_vars_file_test.exs test/host_fleet_converge_test.exs` green.

## 2. The refusal

- [ ] 2.1 After 1.1, write `deployment/FR-1519/S1` and `S2` first in `packages/lagrange_host/test/host_fleet_vars_file_test.exs`; S1 is red on the base, which writes `authorized: []` and goes on. Then add the check of design D3 to `LagrangeHost.Fleet.vars/3`. Oracle: refusing every empty list, clients or not, fails S2. {after: 1.1} {tokens: 25000} {tier: standard}
  Verify: the same command, plus `test/host_fleet_derive_test.exs` and `test/host_fleet_add_test.exs`, green.

## 3. Gates and the real hosts

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate name-the-fleet-file-by-its-run-and-refuse-an-empty-block --strict`. Verify each exits 0. {after: 2.1} {tokens: 15000} {no-behavior: gate runs; no logic} {tier: standard}
- [ ] 3.2 After 3.1 lands, converge `check-178` and `dev-server` once each and read `authorized_keys` of the gate account on `check-178`: the fleet block is present. Record the readings in `docs/agents/measurements.md` as MEASURED with the date and the two host names. Verify the row names both hosts. {after: 3.1} {no-behavior: a real-host check; the logic is graded by 1.1 and 2.1} {tokens: 10000} {tier: standard}
