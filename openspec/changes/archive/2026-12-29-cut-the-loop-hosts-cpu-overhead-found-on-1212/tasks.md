## 1. Commit guards without a compile (`testing/FR-9166`)

- [x] 1.1 Write `testing/FR-9166/S1` and `S2` in `packages/gatehouse/test/gatehouse/step_run_guard_build_test.exs` on a copied fixture checkout. Then make `Mix.Tasks.Gatehouse.Step` run the guards of `Gatehouse.StepRun` (`readonly`, `test_integrity`, `task_ledger`) after `deps.loadpaths --no-deps-check --no-compile` on the build in place, with `Gatehouse.Budget` child flags. Fall back to the compile with its count line when no Gatehouse beam is on the path. {tokens: 30000} {tier: standard}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/step_run_guard_build_test.exs test/gatehouse/step_run_test.exs` green.
  Fault-injection: packages/gatehouse/priv/mix/step_alias.exs:31 -- a guard-only run takes the compiling path
  Caught-by: packages/gatehouse/test/gatehouse/step_run_guard_build_test.exs:72 -- "a guard on a built checkout compiles nothing" (testing/FR-9166/S1) and S2 lost its count line
- [x] 1.2 Proposal 2, found on 178 on 2026-12-18: break the compile cycle that recompiled 8 Lagrange apps on every RESHER seat run with an unchanged lock. `Gatehouse.Config` names the test kit's `ExtensionPointCase` as an atom, not an alias, so Gatehouse holds no compile-time reference to the kit that depends on it. {tokens: 10000}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/compile_cycle_test.exs` green.
  Fault-injection: packages/gatehouse/lib/gatehouse/config.ex:607 -- `contract_test:` back to the alias `LagrangeTestKit.ExtensionPointCase`
  Caught-by: packages/gatehouse/test/gatehouse/compile_cycle_test.exs:10 -- "no gatehouse source refers to a test kit module at compile time"

## 2. The shim's run here (`deployment/FR-2640`)

- [x] 2.1 Write `deployment/FR-2640/S1` and `S2` in `packages/lagrange_host/test/loop_host_mix_test.exs` with a recording `systemd-run` stand-in. Then make `idle_run` in `lagrange-mix` plain `nice -n 19`, and drop `idle()`. No living requirement names the idle scope. The draft `admit-a-fallback-run-under-a-cpu-ceiling` does (its FR-1919 text), so drop the scope from that draft's text as well. {tokens: 20000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_mix_test.exs test/loop_host_mix_local_test.exs` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix -- `idle_run` starts its run through `systemd-run --user --scope --property=CPUWeight=idle` again
  Caught-by: packages/lagrange_host/test/loop_host_mix_test.exs -- "every seat busy and the loop host at 79% CPU: the run overflows here, niced, with the alert" (`deployment/FR-2640/S1`) and "a light gate in the warm checkout stays in its caller's cgroup, niced" (`deployment/FR-2640/S2`)

## 3. Measurements for the follow-ups

- [x] 3.1 {no-behavior: a measurement} On 178, split the 2.7 cores of `gate`'s ssh session scopes between lane-gate entries that were refused and entries that ran, from one hour of `lane-gate-REPO-seats.log` and the session scopes' `cpu.stat`. Record the result as MEASURED in `docs/measurements/2026.md`, and draft proposal 4 if the refusals hold more than 0.5 cores. {tokens: 10000} {tier: mechanical} {no-behavior: moved to verify-finished-changes-on-their-hosts}
- [x] 3.2 {no-behavior: a measurement} Profile the `lagrange` loop watch (0.96 cores) and one steward pass (218 CPU s): reductions per process over 60 s. Record the top 5 processes as MEASURED and put the fix in `cut-the-orchestrators-load-found-on-1122` or a new change. {tokens: 15000} {tier: mechanical} {no-behavior: moved to verify-finished-changes-on-their-hosts}

## 4. Gates and the host

- [x] 4.1 {no-behavior: gate runs; no logic} Run `mix openspec.check`, `openspec validate cut-the-loop-hosts-cpu-overhead-found-on-1212 --strict` and the lane's precommit gate. Verify each exits 0. {tokens: 8000} {tier: gate}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
- [x] 4.2 {needs: person} {no-behavior: a converge and a measurement} After landing, the orchestrator converges 178. Then rerun the 21-minute sampler of `docs/measurements/2026.md`, "Where the CPU of loop host 178 goes", and record the guard class under 0.5 cores, no `beam.smp` in a `run-r*.scope` of `gate`'s `app.slice`, and the busy cores outside tests. {after: 1.1, 2.1} {tokens: 8000} {tier: mechanical} {no-behavior: moved to verify-finished-changes-on-their-hosts}
