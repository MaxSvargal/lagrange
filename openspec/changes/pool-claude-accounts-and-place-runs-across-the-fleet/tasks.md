## 1. Phase 2, the registry and the mirrors (target: every host's facts and rules in one place, one push target per product)

- [ ] 1.1 Write `deployment/FR-587/S1` first in `packages/lagrange_host/test/host_fleet_derive_test.exs` and `S2` in `packages/lagrange_host/test/host_fleet_hosts_test.exs`; red on the base, which has no `never:` and no `hosts` verb. Then add `never:`, the probe record and `mix host.fleet hosts --json` by design D1. Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/host_fleet_derive_test.exs test/host_fleet_hosts_test.exs` green. {tokens: 45000}
  Fault-injection: packages/lagrange_host/lib/lagrange_host/fleet.ex -- `never:` read but not compared with `products`
  Caught-by: `deployment/FR-587/S1` (no error for `axonn` on `dev1`)
- [ ] 1.2 Write `deployment/FR-588/S1` first in `packages/lagrange_host/test/loop_host_fetch_cache_test.exs`, a local play; red on the base, whose clones push where they fetch. Then set `pushurl` from the fleet's loop mirror by design D4. Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_fetch_cache_test.exs --include local_play` green. {tokens: 30000}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/mirrors.yml -- `pushurl` set to the local mirror
  Caught-by: `deployment/FR-588/S1`

## 2. Phase 2, the account pool (target: one rate limit per account over the fleet, a sign-in loss bound to its host)

- [ ] 2.1 Write `coding-loop/FR-841/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/fleet_accounts_test.exs`; red on the base, whose holds live in one host's account directory. Then record limit holds in the canonical loop store and sign-in holds per host by design D3. Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/fleet_accounts_test.exs` green. {tokens: 60000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/accounts.ex -- a sign-in hold placed for every host
  Caught-by: `coding-loop/FR-841/S2` (`h2` skips `a`)
- [ ] 2.2 After 2.1, write `coding-loop/FR-842/S1` and `S2` first in the same file; red on the base. Then count live turns per account over hosts and read a peer dispatcher's count, treating a stale read as full. Verify: the file green. {tokens: 40000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/accounts.ex -- a stale peer read counted as 0
  Caught-by: `coding-loop/FR-842/S2`
- [ ] 2.3 Derive each host's `lagrange_loop_claude_accounts` from the fleet's `accounts:` in `LagrangeHost.Fleet`, with a test in `packages/lagrange_host/test/host_fleet_derive_test.exs` that the derived rows equal a host's hand rows of today. Verify: the file green. {tokens: 25000}
  Fault-injection: packages/lagrange_host/lib/lagrange_host/fleet.ex -- the `user:` key dropped from a derived row
  Caught-by: the equality test (the `dev2` row differs)

## 3. Phase 2, placement (target: a new run goes to the host that has room, and the log says why)

- [ ] 3.1 After 2.1, write `coding-loop/FR-843/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/placement_test.exs` over stub host readings; red with no placement module. Then add the filters, the score and the 10 min drop of design D2 option A, and call it where the watch starts a run. Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/placement_test.exs` green. {tokens: 60000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/placement.ex -- the warm-slot preference applied before the 0.25 margin
  Caught-by: `coding-loop/FR-843/S2` passes but S1 places on the loop host when it has a warm slot

## 4. Gates

- [ ] 4.1 Run `mix gatehouse.step proposal_checks`, `mix openspec.check` and `openspec validate pool-claude-accounts-and-place-runs-across-the-fleet --strict`. Verify each exits 0. {tokens: 6000} {no-behavior: gate runs; no logic}

## 5. On the real hosts (person)

- [ ] 5.1 {person: person/001-write-the-fleet-accounts-and-sign-them-in.md} Answer open questions 1 and 2, write `accounts:` and `never:` (Axonn on dev1) into the fleet file, converge 130 and 178, and sign each listed account in on each host it is listed for. Verify: `mix host.fleet hosts --json` lists every account signed in where the file says. {tokens: 3000} {no-behavior: a person step}
- [ ] 5.2 After 5.1 and a week of placement, record in design.md, `## Evidence`, with `MEASURED <date>`: runs per host, placement lines that dropped a host and why, limit holds and on how many hosts they stopped turns. Oracle: a run placed on a host that then refused it within 10 min is a finding for the hysteresis of D2. {after: 5.1} {tokens: 8000} {no-behavior: a measurement; no logic}
