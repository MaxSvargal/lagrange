## 1. Behaviour

- [x] 1.1 Write `coding-loop/FR-10320/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/unit_reap_test.exs` (`:systemd`, real `systemd-run --user` on 178): a run unit whose BEAM starts a task-gate scope through `TaskGate.scope/1` and `Gate.scoped/3` with a forked grandchild, then the unit stopped, then its BEAM SIGKILLed. Then bind the scope to the caller's own user unit in `packages/lagrange_loop/lib/lagrange/loop/gate.ex` and give each attempt its own scope name in `packages/lagrange_loop/lib/lagrange/loop/runner.ex` (design D1). Add the `:systemd` tier to `ops/tiers.exs` and the loop package's test config. {tokens: 60000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gate.ex -- scoped/3 without the BindsTo and After properties, as on the base
  Caught-by: packages/lagrange_loop/test/lagrange/loop/unit_reap_test.exs -- the scope and the grandchild outlive the stopped unit and the killed BEAM
  Verify: `lagrange-lane-run lagrange files:packages/lagrange_loop/test/lagrange/loop/unit_reap_test.exs --wait 1800` on 178.
- [x] 1.2 Write `coding-loop/FR-10321/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/warm_lock_test.exs`: 16 OS processes build one key 12 times each through `Warm.ensure/4` from a lock file naming a dead pid, while holders are SIGKILLed, and an Erlang holder killed with `:kill`. Then make `Warm.take_lock/1` a `flock(1)` held by a port of the taking process, with `release_lock/1`, in `packages/lagrange_loop/lib/lagrange/loop/warm.ex` and `packages/lagrange_loop/lib/lagrange/loop/slot.ex` (design D3), and rewrite the pid-file case of `packages/lagrange_loop/test/lagrange/loop/warm_seed_test.exs`. {tokens: 50000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/warm.ex -- take_lock/1 as on the base: steal by reading the pid and renaming the file
  Caught-by: packages/lagrange_loop/test/lagrange/loop/warm_lock_test.exs -- two processes enter the build at once; the lock of the killed Erlang holder stays busy
  Verify: `lagrange-lane-run lagrange files:packages/lagrange_loop/test/lagrange/loop/warm_lock_test.exs,packages/lagrange_loop/test/lagrange/loop/warm_seed_test.exs --wait 1800`.
- [x] 1.3 Write `coding-loop/FR-10322/S1` first in `packages/lagrange_loop/test/lagrange/loop/unit_reap_test.exs`: a run unit switches a slot and leaves a process with its cwd at `/`; a switch from the test kills it. Then record the switching run unit's cgroup and kill it through `cgroup.kill` before the reset in `packages/lagrange_loop/lib/lagrange/loop/slot.ex` (design D2). {tokens: 30000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/slot.ex -- stop_inside/1 by working directory alone, as on the base
  Caught-by: packages/lagrange_loop/test/lagrange/loop/unit_reap_test.exs -- the process left at `/` survives the switch
  Verify: as 1.1.
- [x] 1.4 Write `coding-loop/FR-10323/S2` first in `packages/lagrange_loop/test/lagrange/loop/claims_race_test.exs`: a root's `FETCH_HEAD` across reading and claiming. Then fetch through `IdClaims.fetched/3` in `packages/gatehouse_openspec/lib/gatehouse/open_spec/id_claims.ex` and `change_claim.ex` (design D4, D5). {tokens: 40000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/claims.ex -- the fetch through FETCH_HEAD, as on the base
  Caught-by: packages/lagrange_loop/test/lagrange/loop/claims_race_test.exs -- FETCH_HEAD is overwritten
  Verify: `lagrange-lane-run lagrange files:packages/lagrange_loop/test/lagrange/loop/claims_race_test.exs,packages/lagrange_loop/test/lagrange/loop/claims_test.exs --wait 1800`.

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} Run `openspec validate end-a-runs-processes-and-locks-with-it --strict`, `mix gatehouse.openspec.ids` and `mix openspec.check`, and the precommit of the landing batch. Verify each exits 0. {tokens: 10000} {tier: gate}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.

## 3. Evidence

- [x] 3.1 {no-behavior: record} After the deploy, record in design.md, `## Evidence`, with `MEASURED <date>`, the count on 178 over 7 days of `lagrange-task-gate-*` scopes whose run unit is gone and of `take.lock` waits past 10 minutes; target 0 each. {tokens: 5000} {tier: mechanical} {no-behavior: moved to verify-finished-changes-on-their-hosts}
