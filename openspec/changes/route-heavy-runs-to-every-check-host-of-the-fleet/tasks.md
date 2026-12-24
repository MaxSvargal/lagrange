## 1. Gatehouse

- [x] 1.1 Write `testing/FR-1445/S1` first in `packages/gatehouse/test/gatehouse/heavy_route_test.exs`; red on the base, where `dev1` wins as the first listed. Then order ties among remote seats by free cores in `Route.decide/4`. Oracle: ordering by free cores ahead of the finish time sends a run to an idle seat that finishes later. {tokens: 20000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/heavy_route_test.exs` green.
  Fault-injection: free cores ordered ahead of the finish time
  Caught-by: `testing/FR-1445/S1` (the idle `check` with two runs held wins over `dev1`)
- [x] 1.2 After `run-loop-checks-on-a-check-host` task 1.2 is in main, write `testing/FR-1444/S1` first in `packages/gatehouse/test/gatehouse/heavy_host_seats_test.exs`; red where only the host file is read. Then add the user file to the lookup of `Remote.seats/1`. Oracle: reading the user file even when the host file exists gives a loop host its owner's seats twice. {tokens: 20000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/heavy_host_seats_test.exs` green.
  Fault-injection: the user file read although the host file exists
  Caught-by: `testing/FR-1444/S1` (the user file's `mine` seat appears)

## 2. Fleet

- [x] 2.1 After `describe-the-host-fleet-in-one-file` task 1.1, write `deployment/FR-484/S2` first in `packages/lagrange_host/test/host_fleet_derive_test.exs`; red with no workstation rows. Then authorize `workstations` keys on check hosts in `LagrangeHost.Fleet.derive/2`. Oracle: authorizing them on every host lets the workstation push to a loop host's mirror. {tokens: 20000}
  Verify: `cd packages/lagrange_host && mix test test/host_fleet_derive_test.exs` green.
  Fault-injection: workstation keys authorized on every host
  Caught-by: `deployment/FR-484/S2` (`dev` authorizes `mac`)
- [x] 2.2 After `describe-the-host-fleet-in-one-file` task 1.4, write `deployment/FR-484/S1` first in `packages/lagrange_host/test/host_fleet_seats_test.exs`; red with no `seats` subcommand. Then add `mix host.fleet seats`. Oracle: naming loop hosts as seats sends a workstation's run into a loop host's queue. {tokens: 20000}
  Verify: `cd packages/lagrange_host && mix test test/host_fleet_seats_test.exs` green.
  Fault-injection: every fleet host named as a workstation seat
  Caught-by: `deployment/FR-484/S1` (`dev` named for lagrange)

## 3. Real hosts

- [ ] 3.1 {person: person/001-after-1-2-and-2-2.md} After 1.2 and 2.2 and the fleet's task 2.1, add the workstation row, run `mix host.fleet seats` on the workstation, then a lane precommit while 130 runs loops. Verify the route line names 178 and the run goes there. {no-behavior: a recorded run; the logic is graded by 1.1 to 2.2} {tier: standard}

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate route-heavy-runs-to-every-check-host-of-the-fleet --strict`. Verify each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
