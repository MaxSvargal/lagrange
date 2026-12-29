## 1. A fleet row of both roles (`deployment/FR-2201`)

- [x] 1.1 Write `deployment/FR-2201/S1` to `S3` in `packages/lagrange_host/test/host_fleet_derive_test.exs`; then let `LagrangeHost.Fleet` read a role list (`role?/2`), order a dual row's seats and `check_hosts` from itself, and prefix each authorized key by what its client does. {tokens: 30000}
  Fault-injection: packages/lagrange_host/lib/lagrange_host/fleet.ex -- `seats_of/2` keeps the check rows in row order; `prefix/3` gives `restrict` to a forwarder.
  Caught-by: packages/lagrange_host/test/host_fleet_derive_test.exs -- `deployment/FR-2201/S1` (`other` routed first) and `deployment/FR-2201/S2` (`other`'s key without the `git-shell` command).
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/host_fleet_derive_test.exs` green.
- [x] 1.2 Write `deployment/FR-2201/S4` in `packages/lagrange_host/test/host_fleet_primary_test.exs`; then let `mix host.fleet primary` keep the roles when the new primary already holds `:loop`. {tokens: 10000}
  Fault-injection: packages/lagrange_host/lib/mix/tasks/host.fleet.ex -- the roles swapped for every new primary.
  Caught-by: packages/lagrange_host/test/host_fleet_primary_test.exs -- `deployment/FR-2201/S4` (`check` becomes `:loop` alone).
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/host_fleet_primary_test.exs` green.

## 2. Gates and the hosts

- [x] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate route-a-loop-host-to-its-own-seats-first --strict` and the precommit gate. Verify each exits 0. {tokens: 10000}
- [x] 2.2 {needs: person} {no-behavior: a fleet edit and converges on real hosts} After landing: give `check-178` `role: [:loop, :check]` in `dev-server-host` `ops/fleet.exs`, converge 178, then 130. Verify `/etc/lagrange/mix.env` on 178 names `gate@178.172.172.255` first and a mix run of a loop on 178 takes a seat of 178. {after: 1.2} {tokens: 5000} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}
