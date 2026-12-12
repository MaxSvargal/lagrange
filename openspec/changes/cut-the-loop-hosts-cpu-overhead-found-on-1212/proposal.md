## Why

The owner, 2026-12-12 (chat, translated): "The next limit is the CPU of 178: load 90 to 100 on 64 cores. Research it and propose performance changes and optimisations." The aim is more RESHER and Lagrange task ticks per hour on the same host, so this change measures where the CPU of 178 goes (`## Evidence` below, record in `docs/measurements/2026.md`), ranks the fixes by the cores each frees, and specifies the two fixes no open change covers. For the rest it points to the open change that already holds the fix, and extends that change's Evidence.

The measurement shows a load of 86 that does not mean a full CPU. In the same window 28.9% of the CPU was idle and 18.2% was stolen by the hypervisor. Of about 33 busy cores, tests in the lane-gate seats used 9. About 13 went to work that moves no task: commit guards compiling before they read a diff, dependency and tree recompiles, gate VMs whose caller is gone, repeated lane-gate entries, and the loop's own control VMs. The orphaned gate VMs are the shim's run here, started in a transient scope at `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:212`. Steal grows with the guest's own busy time (daily means 6.1% to 15.3%, highest on the busiest days), so each core of overhead removed also cuts some steal.

## Evidence

MEASURED 2026-12-12 on 178 (64 vCPU KVM, 62 GB; loop_host at `bafd20cedd`, lane gate at `3e5c412258`). Window 11:21:39 to 11:42:39 MSK: `pidstat -u -w -h 10` (126 intervals), `vmstat`, `mpstat`, and `ps`, CPU pressure and `systemd-cgtop` every minute. Per-cgroup `cpu.stat` was diffed over 601 s, which also counts processes that start and end between samples. Every number is a row in `docs/measurements/2026.md`, "Where the CPU of loop host 178 goes".

### The host

| What | Value |
|---|---|
| One-minute load, mean (min, max) | 86.4 (69.1, 101.3) |
| user, nice, system, iowait | 18.2%, 15.8%, 14.6%, 4.0% |
| steal | 18.2% (11.6 cores) |
| idle | 28.9% (18.5 cores) |
| CPU pressure `some avg60`, mean (max) | 24.7% (30.2%); the lane gate's bound is 30 |
| context switches, interrupts per second | 264,138; 106,092 |
| swap | 7 of 7 GB used |

### CPU by owner (mean cores over 21 min; pidstat total about 35, `mpstat` busy 31.4)

| Owner | Cores | Moves a task? |
|---|---|---|
| Lane-gate seat runs: `mix test` 7.6, `mix precommit` 1.1, others 0.4 | 9.1 | yes |
| Commit guards `readonly`, `test_integrity`, `task_ledger` (24 VMs; one `readonly` used 1,060 CPU s in 809 s) | 4.5 | barely: each reads one diff |
| Gate steps outside a seat (`source_rules` 1.1, `format` 0.9, test-kit inventory 1.0, `gatehouse.handback` 0.7) | 4.0 | yes |
| `mix compile`, `deps.get`, `deps.compile` VMs (one warm-run compile used 867 CPU s) | 3.8 | no, when the lock and the base did not move |
| Short-lived and unclassified VMs (mostly compiles and tests between samples) | 3.7 | partly |
| Loop gate `gatehouse.run precommit` VMs, 4 of them with their loop run gone for 4.5 to 17.6 h | 2.2 | the 4 orphans: no (0.55 cores, 29,344 CPU s so far) |
| Rootless Docker test Postgres | 1.7 | yes |
| Loop `watch` (0.96 cores for 13.7 h), `run` and `deliver` VMs | 1.6 | control |
| Tests that coders and lanes ran outside a seat | 1.1 | yes |
| Steward (218 CPU s per 5-min pass, `+S 64`) | 0.6 | control |
| Shell glue 0.8, `vmhealth` 0.6, agent CLIs 0.6, git 0.2, loop Postgres 0.2, ssh and sshd 0.1 | 2.5 | mixed |
| ssh session scopes of `gate`, the lane-gate entries outside their seat unit (cgroup) | 2.7 | entry work; 44 entries a minute, 36 of them to 178 itself, 20 distinct specs |

### The suspects of the brief

- **(a) 64 schedulers in every VM: mostly refuted.** 21 of 53 VMs run `+S 64`, and 16 of those are idle loop `run`/`deliver` VMs at 0.0% CPU and 3 to 5 context switches a second each. Every VM whose `ERL_AFLAGS` this account could read had busy-wait off. Over 20 s the `+S 64` VMs made 22,289 context switches a second, the `+S 8` VMs 52,986 and the `+S 2` VMs 92,248, so the switches follow the work, not the scheduler count. The busy `+S 64` VMs are the commit guards and the steward, which run outside a seat's `ERL_AFLAGS`. Bounding them is part of proposal 1.
- **(b) Repeated cold compiles: confirmed, the largest cost.** Compile VMs used 3.8 cores and the guards 4.5. 4 of 33 seat last logs rebuilt 63 to 141 dependency apps (3,748 to 5,130 files). A read-only `mix gatehouse.openspec.id_next` in this fresh lane worktree was refused a seat ("MemAvailable 37397 MB less 30356 MB still due ... the host is busy") and then ran here. It compiled 116 dependency apps and 4,155 files in 900 s before its timeout. Its retry was refused for CPU pressure 32.46 over the bound 30.
- **(c) Test Postgres contention: refuted for CPU.** The test containers used 1.7 cores and the loop cluster 0.2. Their slice already has `CPUWeight=2000` (`deployment/FR-1596`, live). Two seat logs show Postgrex handshake timeouts, which point to connections or swap, not CPU.
- **(d) ssh churn: the cost is entry work, not crypto.** The ssh and sshd processes used 0.1 cores. The `gate` session scopes used 2.7 cores, for 44 entries a minute: 36 of them looped back to `gate@178` and asked only 20 distinct specs. The `mix` shim (`lagrange-mix`) re-sends its bundle every `LAGRANGE_MIX_POLL_S` (15 s) while it waits, and several loop runs at the same `main` tree each asked the same `task_ledger` guard (10 asks in one minute).
- **(e) Idle or orphan VMs: idle ones cost nothing, orphans cost 0.55 cores.** The 4 orphan `gatehouse.run precommit` VMs run in `app.slice/run-r*.scope` with weight idle and nice 19. They are the shim's run here (`LAGRANGE_MIX_RUN=fallback`, `lagrange-mix:212`), started in a transient scope outside the caller's unit. When the loop run's unit stopped (`coding-loop/FR-475`), its cgroup kill did not reach them.
- **(f) Steal: confirmed and large (18.2% now), outside our control.** It follows the guest's own busy time, so the only lever is less busy time.
- **Also found:** `gate`'s `app.slice` has `CPUWeight=1000` against 100 for `lagrange.slice`, where the seats run, so the guards and warm runs there outrank seat tests 10 to 1 under contention. One lane's Bash tool shell spun at 100% for at least 12 min.

### Status of the related changes on 178

Every change below is `approved` and not archived. Its code, where it has any, is in the deployed pin `bafd20cedd`.

| Change | Ids | Tasks done | Live on 178 |
|---|---|---|---|
| `bound-the-schedulers-of-gate-and-test-vms` | `testing/FR-1284`, `coding-loop/FR-419` | 6 of 7 (2.2, the measurement, open) | yes for gate checks and coder turns (`+S 2`, `+S 8` seen); not for the shim's run here, the guards or the steward (`+S 64`) |
| `bound-a-heavy-runs-schedulers-by-its-budget` | `testing/FR-1478`, `FR-1479` | 4 of 6 | yes (`prepush.env`: budget 26, weight 13) |
| `set-the-vm-scheduler-flags-through-the-host-role` | `deployment/FR-397` | 0 of 7 | no; the busy-wait flags come from `environment.d` (`deployment/FR-2306`), and `lane-gate-lagrange.env` holds a hand block `ERL_AFLAGS='+S 8:8 +SDcpu 8:8'` |
| `keep-a-warm-mix-node-per-sandbox` | `sandbox/FR-341` | 0 of 5 | no; covers build sandboxes, not 178 |
| `admit-coders-and-agents-by-measured-load` | `testing/FR-1433`, `coding-loop/FR-619` | 3 of 4 | code yes |
| `admit-a-gate-run-by-cpu-pressure-and-free-memory` | `deployment/FR-1586`, `FR-1587` | 2 of 4 | yes, `LANE_GATE_CPU_PRESSURE=30` |
| `count-a-hosts-effective-cores-in-its-load-rules` | `deployment/FR-538`, `FR-539` | 2 of 4 | yes, `LANE_GATE_LOAD_CORES=0` (measured net of steal) |
| `give-test-databases-cpu-priority-over-the-runs` | `deployment/FR-1596` | 0 of 2 | yes, `user.slice` weight 2000 |
| `count-dependency-recompiles-in-every-gate` | `testing/FR-2053`, `FR-2054` | 0 of 4 | no |
| `seed-each-lane-gate-seat-from-a-warm-build-of-main` | `deployment/FR-1523`, `FR-1524` | 0 of 2 | no |
| `cut-the-orchestrators-load-found-on-1122` | `coding-loop/FR-1499`, `deployment/FR-548`, others | 0 of 17 | no |

## What Changes

The proposals, ranked by the cores each frees on 178 at today's work. The expected gains add up to about 10 to 12 of the 33 busy cores, before the steal that goes with them.

1. **Commit guards read the diff without compiling the tree (`testing/FR-9162`, new here).** `readonly`, `test_integrity` and `task_ledger` are read steps. Today `mix gatehouse.step NAME` first compiles the tree it is run in, and its dependencies too, in a seat or in the shim's warm checkout, at `+S 64`. The guards now load the code of the build the checkout already has and read the tree's files as data. With no built Gatehouse at all, a guard compiles as before and says how much it compiled. **Expected: 4.5 to under 0.5 cores, about 4 cores freed**, and a task commit's guard wait falls from minutes (809 s and 461 s measured) to seconds, which counts directly in ticks per hour. **Risk:** a diff that changes Gatehouse's own guard code is judged by the guard code of the build in place, which is the base's. That is the right judge for a commit hook, and the full precommit on the head still runs the tree's own code. **Verify:** rerun the sampler. The guard class is under 0.5 cores, and a guard's VM lives under 30 s on a seat whose last tree differs.
2. **No dependency rebuild on a seat or a warm run whose lock did not move.** This is the fix of `seed-each-lane-gate-seat-from-a-warm-build-of-main` (`deployment/FR-1523`, `FR-1524`), counted by `count-dependency-recompiles-in-every-gate` (`testing/FR-2053`, `FR-2054`). Both are approved, with 0 tasks done. This change adds no requirement for it; it extends the first change's Evidence with the 178 numbers. **Expected: about 3 of the 3.8 compile cores**, plus a share of the 3.7 short-lived ones. **Risk:** a stale warm build hides a dependency change; FR-2054's warning catches it. **Verify:** the `deps compile` row reads 0 apps on a seat whose lock did not move, and the compile class is under 1 core.
3. **The shim's run here stays in its caller's unit (`deployment/FR-2638`, new here).** `lagrange-mix` starts its fallback and warm runs in a new `systemd-run --user --scope` in `app.slice`. That scope escapes the loop run's unit, so it outlives the run, and it lands under `app.slice`'s weight of 1000. The run now stays in its caller's cgroup at `nice -n 19`, so stopping the caller's unit stops it (`coding-loop/FR-475`), and it carries the seat's `ERL_AFLAGS` share. This removes the wrong mechanism instead of adding a reaper. **Expected: 0.55 cores now (4 orphans), and no more such VMs that live for hours.** Moving the guards and warm runs out of the weight-1000 slice also stops them outranking seat tests. **Risk:** a caller with no unit (an interactive shell) loses the idle weight and keeps only nice 19. **Verify:** no `run-r*.scope` under `gate`'s `app.slice` holds a `beam.smp`, and no VM's parent is `systemd --user` an hour after its run.
4. **One lane-gate ask per tree and spec, without ssh to the host itself.** The entries looped back over ssh used 2.7 cores, 36 of 44 a minute, 20 distinct specs. The shim should join the queue (`--detach` and `attach`) instead of re-sending its bundle every 15 s, and on the check host itself call `lagrange-lane-gate` without ssh, as `testing/FR-1452` already requires of Gatehouse's seats. This is left to a follow-up change after task 3.1 splits the 2.7 cores between refusals and runs. **Expected: about 1 to 1.5 cores.** **Risk:** the cross-account hop (`dev1bel` to `gate`) needs a narrow sudoers rule in place of ssh. **Verify:** lane-gate entries a minute equal the distinct asks, and the `gate` session scopes use under 1 core.
5. **The loop's control VMs.** The `lagrange` watch held 0.96 cores for 13.7 h, and a steward pass takes 218 CPU s every 5 min at `+S 64`. Task 3.2 profiles both: reductions per process over 60 s. `perf` is not installed on 178. The fix goes to `cut-the-orchestrators-load-found-on-1122` (`coding-loop/FR-1499`) or a new change. **Expected: about 1 to 1.2 cores.** **Risk:** a slower watch tick delays a decision; measure the decision latency before and after.

Smaller, and not done here: bounding the idle `+S 64` loop VMs (0 CPU, memory only) and the spinning tool shell (an agent-harness defect, not the platform's).

## Non-Goals

- Converging 178, restarting a service or changing a role: the orchestrator converges after landing.
- Admitting more work by CPU pressure or load. Admission already reads pressure (`deployment/FR-1586`), and freeing the cores above lowers that pressure under its bound of 30.
- The memory admission that refused the id lookup (30,356 MB "still due" against 37,397 MB available) and the full swap: both are worth their own change.
- Steal: the hypervisor's, outside the platform.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-9162` (a commit guard reads the tree without compiling it).
- `deployment`: `deployment/FR-2638` (the shim's run here stays in its caller's unit).

## Impact

- `packages/gatehouse/lib/gatehouse/step_run.ex`, `packages/gatehouse/lib/mix/tasks/gatehouse.step.ex`: guards on the build in place.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix`: `idle_run` gives way to `nice -n 19` in the caller's cgroup.
- `packages/gatehouse/test/`, `packages/lagrange_host/test/loop_host_mix_test.exs`: the scenarios.
- `docs/measurements/2026.md`: the record.
