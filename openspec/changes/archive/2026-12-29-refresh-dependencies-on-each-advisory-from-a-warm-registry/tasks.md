## 1. The trigger

- [x] 1.1 Write `coding-loop/FR-577/S1` first in `packages/lagrange_loop/test/lagrange/loop/deps_refresh_trigger_test.exs` with the refresh command stubbed; red on the base, where the watch starts nothing on the event. Then add the trigger of design D1 to `Lagrange.Loop.Watch`. Oracle: a trigger keyed by package alone skips a second advisory for the same package. {tokens: 80000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/deps_refresh_trigger_test.exs` green, S1 red on the base.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- the tick never calls `Lagrange.Loop.DepsRefresh.tick/3`, the base where the watch starts nothing on the event
  Caught-by: packages/lagrange_loop/test/lagrange/loop/deps_refresh_trigger_test.exs:30 -- "two lanes' findings of one advisory start one refresh, in the first tick" (no refresh started)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/deps_refresh.ex -- a refresh keyed by package alone
  Caught-by: packages/lagrange_loop/test/lagrange/loop/deps_refresh_trigger_test.exs:45 -- "a second advisory for the same package starts its own refresh" (the second advisory was skipped)

## 2. The cache

- [x] 2.1 Write `deployment/FR-432/S1` and `S2` first in `packages/lagrange_host/test/loop_host_hex_cache_test.exs`: S2 renders the role's templates; S1 runs the fetch wrapper with `HEX_HOME` on a fixture cache and an unreachable `HEX_API_URL`. Both are red on the base. Then add the cache of design D3 and the retry of D4 to the `loop_host` role, `lagrange-lane-gate` and `repo.yml`. Oracle: a retry without `HEX_OFFLINE` fails S1 at the second fetch. {tokens: 80000}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_hex_cache_test.exs` green, S1 and S2 red on the base.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-hex-deps-get -- the retry ran `mix deps.get` without `HEX_OFFLINE=1`
  Caught-by: packages/lagrange_host/test/loop_host_hex_cache_test.exs:79 -- "hex.pm does not answer: the fetch succeeds from the cache and records one fallback" (the second fetch failed online)

## 3. Figures and gates

- [x] 3.1 Before 2.1 lands, count the host `mix deps.get` failures on the network over the 7 days before from the lane gate and setup logs, and record the figure under this task and in `docs/agents/measurements.md` as `MEASURED <date>`. Verify: the figure and the command are written here. {tokens: 15000} {no-behavior: a measurement} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}
- [x] 3.2 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate refresh-dependencies-on-each-advisory-from-a-warm-registry --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
