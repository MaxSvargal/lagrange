## 1. Harness hosts and mirrors (target: every host's harness, rules and facts in one place, one push target per product)

- [ ] 1.1 Write `deployment/FR-587/S1` first in `packages/lagrange_host/test/host_fleet_derive_test.exs` and `S2` in `packages/lagrange_host/test/host_fleet_hosts_test.exs`; red on the base, which has no `harness:`, no `never:` and no `hosts` verb. Then add `harness:`, `never:`, the probe record and `mix host.fleet hosts --json` by design D1. Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/host_fleet_derive_test.exs test/host_fleet_hosts_test.exs` green. {tokens: 45000} {tier: standard}
  Fault-injection: packages/lagrange_host/lib/lagrange_host/fleet.ex -- `harness:` accepted on `:loop` rows only
  Caught-by: `deployment/FR-587/S2` (the `check-178` row fails the derive)
- [ ] 1.2 Write `deployment/FR-588/S1` first in `packages/lagrange_host/test/loop_host_fetch_cache_test.exs`, a local play; red on the base, whose clones push where they fetch. Then set `pushurl` from the fleet's loop mirror by design D3. Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_fetch_cache_test.exs --include local_play` green. {tokens: 30000} {tier: standard}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/mirrors.yml -- `pushurl` set to the local mirror
  Caught-by: `deployment/FR-588/S1`

## 2. The account pool (target: one rate limit per account over the fleet, a sign-in loss bound to its host, the Axonn exception recorded)

- [ ] 2.1 Write `coding-loop/FR-841/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/fleet_accounts_test.exs`; red on the base, whose holds live in one host's account directory. Then record limit holds in the canonical loop store and sign-in holds per host by design D2. Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/fleet_accounts_test.exs` green. {tokens: 60000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/accounts.ex -- a sign-in hold placed for every host
  Caught-by: `coding-loop/FR-841/S2` (`h2` skips `a`)
- [ ] 2.2 After 2.1, write `coding-loop/FR-841/S3` and `S4` first in the same file; red on the base, which knows no `home` or `exceptions:`. Then skip an account whose home host never holds the product unless a live entry names both and the cap of half the account's `turns` is not reached, and put the entry in the turn's event, by design D2. Verify: the file green. {tokens: 30000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/accounts.ex -- the entry matched by account only, ignoring the product
  Caught-by: `coding-loop/FR-841/S3` with a second case, an entry for product `other`, which must still skip `d`
- [ ] 2.3 After 2.1, write `coding-loop/FR-842/S1` and `S2` first in the same file; red on the base. Then count live turns per account over hosts and read a peer harness's count, treating a stale read as full. Verify: the file green. {tokens: 40000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/accounts.ex -- a stale peer read counted as 0
  Caught-by: `coding-loop/FR-842/S2`
- [ ] 2.4 Derive each host's `lagrange_loop_claude_accounts` from the fleet's `accounts:` and `harness:` rows in `LagrangeHost.Fleet`, with a test in `packages/lagrange_host/test/host_fleet_derive_test.exs` that the derived rows equal a host's hand rows of today. Verify: the file green. {tokens: 25000}
  Fault-injection: packages/lagrange_host/lib/lagrange_host/fleet.ex -- the `user:` key dropped from a derived row
  Caught-by: the equality test (the `dev2` row differs)

## 3. Workspaces on the harness's host (target: a run lives where its harness is, and status says where)

- [ ] 3.1 Write `coding-loop/FR-843/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/harness_host_test.exs` over a stub fleet; red on the base, whose run row has no `harness_host` and whose harness knows no `never:`. Then record `harness_host`, refuse a never product at the take, and print the host in `status` by design D4. Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/harness_host_test.exs` green. {tokens: 35000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/accounts.ex -- the `never:` check made on the account's home host instead of the harness's host
  Caught-by: `coding-loop/FR-843/S2` (a harness on `dev1` takes `axonn` through an account homed elsewhere)

## 4. On the real hosts (person)

- [ ] 4.1 {person: person/001-write-the-fleet-harnesses-and-sign-the-accounts-in.md} Write `accounts:` (today's two accounts of 130), `harness:`, `never:` (Axonn on dev1) and one Axonn exception entry (one named dev1 account, at most half its `turns`, with an end date) into the fleet file, converge each harness host, and sign each listed account in on each host it is listed for. Verify: `mix host.fleet hosts --json` lists every account signed in where the file says. {tokens: 3000} {no-behavior: a person step} {tier: standard}
- [ ] 4.2 After 4.1 and a week of the pool, record in design.md, `## Evidence`, with `MEASURED <date>`: turns per account per host, limit holds and on how many hosts they stopped turns, sign-in holds by host, and turns taken under each exception. Oracle: a turn started on any host for an account inside its fleet limit hold is a finding against `coding-loop/FR-841`. {after: 4.1} {tokens: 8000} {no-behavior: a measurement; no logic} {tier: standard}
