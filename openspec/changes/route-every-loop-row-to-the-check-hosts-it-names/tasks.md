## 1. One route computation (no behaviour change)

- [ ] 1.1 {no-behavior: a refactor; the existing derive, seats, converge and primary tests are its oracle} Add the pure `LagrangeHost.Fleet.Route` (`build/1` -> seats per row, clients per row with their kind, chains per product) and make `seats_of/2`, `forwarders/3`, `clients/2`, `prefix/3`, `check_hosts/2` and `seats/2` read it, built once in `derive/2`. {tokens: 25000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/host_fleet_derive_test.exs test/host_fleet_seats_test.exs test/host_fleet_converge_test.exs test/host_fleet_primary_test.exs` green with no test edited.

## 2. Explicit routes and forbidden hosts (`deployment/FR-2234`, `deployment/FR-2235`)

- [ ] 2.1 Write `deployment/FR-2234/S1` to `S3` in `packages/lagrange_host/test/host_fleet_derive_test.exs`; then let the row check require `checks` on a row holding `:loop` (non-empty, each a check row sharing a product) and drop the product-match default from `Route`. Add `checks` to every loop row of the existing fleet fixtures. {tokens: 25000} {tier: standard}
  Fault-injection: packages/lagrange_host/lib/lagrange_host/fleet/route.ex -- keep `Map.get(row, :checks, all_check_rows_sharing_a_product)`; packages/lagrange_host/lib/lagrange_host/fleet.ex -- accept a `checks` entry that is a loop row.
  Caught-by: packages/lagrange_host/test/host_fleet_derive_test.exs -- `deployment/FR-2234/S1` (no refusal) and `deployment/FR-2234/S2` (the loop row `other` accepted).
  Verify: as 1.1.
- [ ] 2.2 Write `deployment/FR-2235/S1` and `S3` in `packages/lagrange_host/test/host_fleet_derive_test.exs` and `S2` in `packages/lagrange_host/test/host_fleet_converge_test.exs`; then read `forbidden` in `LagrangeHost.Fleet.read/1` and check every derived value of `derive/2` against it before returning. {tokens: 25000} {tier: standard}
  Fault-injection: packages/lagrange_host/lib/lagrange_host/fleet.ex -- match entries by `name` only; skip the check of `forwards`.
  Caught-by: packages/lagrange_host/test/host_fleet_converge_test.exs -- `deployment/FR-2235/S2` (the entry is an ssh address; the forward is written).
  Verify: as 1.1.
- [ ] 2.3 `mix host.fleet add --role loop` takes `--checks NAME[,NAME]` and refuses without it; update `packages/lagrange_host/usage-rules/hosts.md` for `checks` and `forbidden`. {tokens: 8000} {tier: standard}
  Fault-injection: packages/lagrange_host/lib/mix/tasks/host.fleet.ex -- write the loop row without `checks`.
  Caught-by: packages/lagrange_host/test/host_fleet_add_test.exs -- the add of a loop row with no `--checks` is refused.
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/host_fleet_add_test.exs` green.

## 3. Gates and the hosts

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix openspec.check`, `openspec validate route-every-loop-row-to-the-check-hosts-it-names --strict` and the lane's precommit gate. Verify each exits 0. {tokens: 8000} {tier: standard}
- [ ] 3.2 {needs: person} {no-behavior: fleet edits and converges on real hosts} After landing: add `checks` to each loop row of every host repository's `ops/fleet.exs` and `forbidden` with dev1 for every product to 217's fleet; converge 217. Verify `/etc/lagrange/mix.env` on 217 names no host of 130 and `mix host.converge` of each fleet host passes the read. {after: 2.2} {tokens: 5000} {tier: standard}
