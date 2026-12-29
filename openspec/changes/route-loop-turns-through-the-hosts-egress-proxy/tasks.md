## 1. The proxy as host inventory (`deployment/FR-2206`)

- [x] 1.1 Write `deployment/FR-2206/S1` and `S2` in `packages/lagrange_host/test/toolchain_egress_proxy_test.exs`, red on the base. Then render `HTTPS_PROXY`, `HTTP_PROXY` and `NO_PROXY` from `lagrange_loop_egress_proxy` and `lagrange_loop_no_proxy` into `[env]` of `roles/toolchain/templates/mise.toml.j2`, both defaulted in `roles/toolchain/defaults/main.yml` with no URL. Fault-injection plan: delete the `HTTPS_PROXY` line of the template; S1 fails. {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/toolchain_egress_proxy_test.exs --include local_play` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/toolchain/templates/mise.toml.j2 -- the `HTTPS_PROXY` line is deleted
  Caught-by: packages/lagrange_host/test/toolchain_egress_proxy_test.exs -- "the inventory's proxy is the turn environment's, with the local no-proxy list"

## 2. A turn that reached no API (`coding-loop/FR-2135`)

- [x] 2.1 Write `coding-loop/FR-2135/S1` in `packages/lagrange_loop/test/lagrange/loop/no_egress_test.exs`, red on the base. Then `Stream.no_egress/1` and the `{:error, {:no_egress, text}}` clause of `Cli` turn's end. Fault-injection plan: delete the `Stream.no_egress` clause in `agent/cli.ex`; S1's CLI test and S2's run test fail. {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/no_egress_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex -- the `Stream.no_egress` clause of the turn's end is removed
  Caught-by: packages/lagrange_loop/test/lagrange/loop/no_egress_test.exs -- "the CLI ends such a turn as an error, not as a turn that moved no line"
- [x] 2.2 Write `coding-loop/FR-2135/S2` in the same file, red on the base. Then hold every pool account in `Accounts` (`LimitHold.no_egress/1`, skipped by `AccountState.quota/1`), park the run in `Runner` with a `harness_fault` event of cause `egress`, and open the `egress:<host>` notice. Fault-injection plan: drop the hold loop in `accounts.ex`; both S2 tests fail. {tokens: 40000} {tier: standard}
  Verify: as 2.1.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/accounts.ex -- a no-egress turn holds no account of the pool
  Caught-by: packages/lagrange_loop/test/lagrange/loop/no_egress_test.exs -- "a turn that reached no API holds every account of the pool and starts no other"

## 3. The start proves egress (`coding-loop/FR-2136`)

- [x] 3.1 Write `coding-loop/FR-2136/S1` and `S2` in the same file against a local listener and a closed local port, red on the base. Then the `curl` probe of `Cli.auth_status/1` on both paths, its refusal line in `Preflight`, and the notice of a refused start in `Runner`; existing tests that check a signed-in CLI pass `egress: false`. Fault-injection plan: answer `:ok` for a signed-in CLI without the probe; S1 and S2 fail; drop the refused start's notice; S2 fails. {tokens: 40000} {tier: standard}
  Verify: as 2.1, and the CLI-adapter test files with `ANTHROPIC_BASE_URL=http://127.0.0.1:1`, so a test that probes by default fails.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex -- a signed-in CLI is answered `:ok` without the egress probe
  Caught-by: packages/lagrange_loop/test/lagrange/loop/no_egress_test.exs -- "a refused connection or a 403 is no egress, a 401 reaches the API"

## 4. The steward's clone (`deployment/FR-2207`)

- [x] 4.1 Write `deployment/FR-2207/S1` in `packages/lagrange_host/test/loop_host_steward_checkout_test.exs`, a play test and a play-free test of the clone tasks' flags, red on the base. Then `--no-local` on both clone tasks of `roles/loop_host/tasks/steward_checkout.yml`. Fault-injection plan: drop `--no-local` from the first clone task; the play-free test fails. {tokens: 20000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_steward_checkout_test.exs --include local_play` in a container (a converged host refuses local plays); the play-free test green anywhere.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/steward_checkout.yml -- `--no-local` is dropped from the first clone task
  Caught-by: packages/lagrange_host/test/loop_host_steward_checkout_test.exs -- "each steward clone task's flags clone past a quarantine a local clone cannot open"

## 5. Gates

- [ ] 5.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate route-loop-turns-through-the-hosts-egress-proxy --strict`, and the precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}

## 6. Rollout on 178

- [ ] 6.1 {no-behavior: inventory and converge; a person's step} Add `lagrange_loop_egress_proxy: http://127.0.0.1:7897` to host 178's inventory, converge the loop host, and check that `/etc/lagrange-loop/mise.toml` holds the three lines the hotfix wrote and the converge reports no other change. {tokens: 5000} {tier: standard}
  Verify: `mix lagrange.loop doctor` on 178 reports the sign-in ok for each account.
