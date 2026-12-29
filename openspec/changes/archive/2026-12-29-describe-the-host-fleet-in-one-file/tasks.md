## 1. Fleet

- [x] 1.1 Write `deployment/FR-478/S1` to `S3` first in `packages/lagrange_host/test/host_fleet_derive_test.exs`; red with no `LagrangeHost.Fleet`. Then add `LagrangeHost.Fleet.read/1` and `derive/2`. Oracle: a star from the first host instead of a chain makes `dev` forward lagrange to `loop2` and fails S1. {tokens: 40000}
  Verify: `cd packages/lagrange_host && mix test test/host_fleet_derive_test.exs` green.
  Fault-injection: packages/lagrange_host/lib/lagrange_host/fleet.ex -- the next host taken as the last holder, a star from the end
  Caught-by: packages/lagrange_host/test/host_fleet_derive_test.exs -- "each product's hosts form a chain in row order"
- [x] 1.2 After 1.1, write `deployment/FR-479/S1` and `S2` first in `packages/lagrange_host/test/host_fleet_converge_test.exs`; red with no `fleet` key. Then let `LagrangeHost.load/1` take `fleet` and `mix host.converge` pass the derived values. Oracle: overwriting a row's own `forward` fails S1. {tokens: 40000}
  Verify: `cd packages/lagrange_host && mix test test/host_fleet_converge_test.exs test/host_declaration_test.exs` green.
  Fault-injection: packages/lagrange_host/lib/lagrange_host/fleet.ex -- the derived forward written over a row's own
  Caught-by: packages/lagrange_host/test/host_fleet_converge_test.exs -- "the converge carries the derived forward and keeps a row's own"
- [x] 1.3 Write `deployment/FR-480/S1` first in `packages/lagrange_host/test/loop_host_fleet_test.exs`, a local play of `tasks/fleet.yml` against scratch paths; red with no task file. Then add `tasks/fleet.yml` and include it from `tasks/main.yml` when `lagrange_fleet` is set. Oracle: writing `authorized_keys` whole loses the person's key. {tokens: 50000}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_fleet_test.exs --include local_play` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/fleet.yml -- the authorized lines written as the whole `authorized_keys` with `copy`
  Caught-by: packages/lagrange_host/test/loop_host_fleet_test.exs -- deployment/FR-480/S1 (the person's key is gone)
- [x] 1.4 After 1.2, write `deployment/FR-481/S1` and `S2` first in `packages/lagrange_host/test/host_fleet_add_test.exs` with scripted runners; red with no task. Then add `mix host.fleet add`. Oracle: converging every host instead of those sharing a product converges `other` and fails S1. {tokens: 50000}
  Verify: `cd packages/lagrange_host && mix test test/host_fleet_add_test.exs` green.
  Fault-injection: packages/lagrange_host/lib/mix/tasks/host.fleet.ex -- every other host converged instead of `Fleet.sharing/2`
  Caught-by: packages/lagrange_host/test/host_fleet_add_test.exs -- deployment/FR-481/S1 (`other` converged)
- [x] 1.5 After 1.3: the converges of 130 on 2026-11-21 wrote `/etc/lagrange/heavy-seats.exs` from the fleet and then removed it again, because `tasks/check_hosts.yml` removes the file at the same path whenever `lagrange_loop_check_hosts` is empty, which a fleet requires. Write a second `deployment/FR-480/S1` case first in `packages/lagrange_host/test/loop_host_fleet_test.exs` that plays `fleet.yml` then `check_hosts.yml`, as `tasks/main.yml` does; red on the base. Then let the check-host tasks remove the file only without a fleet, and let `fleet.yml` remove it when the fleet derives no seats. Oracle: the removal left in `check_hosts.yml` leaves no seats file after the first converge. {tokens: 20000}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_fleet_test.exs test/loop_host_check_hosts_test.exs --include local_play` green (3 tests, 0 failures); red on the base with `File.read!/2` finding no seats file after the first converge.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/fleet.yml -- the removal for a fleet that derives no seats taken out
  Caught-by: packages/lagrange_host/test/loop_host_fleet_test.exs -- "the check-host tasks after the fleet's keep its seats file"
  Result: with the fault the stale seats file stayed after the converge with no seats; the base's `check_hosts.yml` failed the same test at its first read.
- [x] 1.6 After 1.4, write `deployment/FR-481/S3` first in `packages/lagrange_host/test/host_fleet_add_test.exs`; red while `add` takes any name. Then refuse a name the new host repository's inventory does not hold, before the scan. Oracle: the converge of 130 on 2026-11-21 refused `dev-130` after the row was written, as `dev-server` is its inventory name. {tokens: 15000}
  Verify: `cd packages/lagrange_host && mix test test/host_fleet_add_test.exs` green.
  Fault-injection: packages/lagrange_host/lib/mix/tasks/host.fleet.ex -- the inventory check removed from `Mix.Tasks.Host.Fleet.add/4`
  Caught-by: packages/lagrange_host/test/host_fleet_add_test.exs -- deployment/FR-481/S3 (the add returns `:ok`)

## 2. Real hosts

- [x] 2.1 {person: person/001-from-dev-server-host-run-mix.md} From `dev-server-host`, run `mix host.fleet add` for 130, 178 and 217 in that order, then drop the hand `forward`/`forward_key` rows and hand keys from the three host repositories and converge each twice. Verify a push to 130's lagrange mirror reaches 178 and 217 and the second converges change nothing. {no-behavior: a recorded run on real hosts; the logic is graded by 1.1 to 1.4} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}

## 3. Gates

- [x] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate describe-the-host-fleet-in-one-file --strict`. Verify each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
