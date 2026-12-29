## 1. The fallback admission (`coding-loop/FR-1919`, `deployment/FR-1676`, `deployment/FR-1677`)

- [x] 1.1 Replace the load test of `lagrange-mix` (`room_here`) by the CPU busy share under `LAGRANGE_MIX_CPU_CEIL_PCT` from two `/proc/stat` readings (`LAGRANGE_MIX_STAT` FIRST:SECOND in tests) and the disk floor on `TMPDIR` and the work tree; the scenarios `coding-loop/FR-1919/S2`, `S3`, `S5` and `deployment/FR-1676/S2`, `S3` in `packages/lagrange_host/test/loop_host_mix_test.exs` read the CPU doubles `stat79` and `stat80`. {tokens: 30000} {tier: standard}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix -- admit at `busy <= ceiling` instead of `busy < ceiling`; drop the disk loop of `room_here`.
  Caught-by: packages/lagrange_host/test/loop_host_mix_test.exs -- `coding-loop/FR-1919/S3` (80% runs here, "local mix" logged) and `coding-loop/FR-1919/S5` (the run falls back with no floor line).
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH=../../deps mix test test/loop_host_mix_test.exs test/loop_host_mix_local_test.exs` green on 178.
- [x] 1.2 Cap the runs here with `LAGRANGE_MIX_LOCAL_SLOTS` flock slots under `LAGRANGE_MIX_SLOT_DIR`, taken after the room test, held on fd 8 through the exec; run them at nice 19 in the cgroup of the caller (`deployment/FR-2640`); admit the warm run of `deployment/FR-2022` by the same room and slot after its `mix.lock` check; `packages/lagrange_host/test/loop_host_mix_local_test.exs` gives its light runs `stat79`. {tokens: 25000} {tier: standard}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix -- `take_slot` returns 0 without the flock; `warm_run` skips `admit_here`.
  Caught-by: packages/lagrange_host/test/loop_host_mix_test.exs -- `coding-loop/FR-1919/S4` (no "slots of this host are taken" line); packages/lagrange_host/test/loop_host_mix_local_test.exs -- `deployment/FR-2022/S2` and `S4` stay green only with the room test (80% holds the local run).
  Verify: as 1.1.
- [x] 1.3 Read `LAGRANGE_MIX_HOST` as a list: the shim tries each further host with `--fallback`, counts any refusal of it as a refusal, says `build:fallback:HOST` once and logs its row when one takes the run; `lagrange-lane-gate` takes `--fallback` and `refusal()` refuses such a claim while `cpu_busy` is at or over `LAGRANGE_MIX_CPU_CEIL_PCT`. {tokens: 30000} {tier: deep}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- drop the `--fallback` branch of `refusal()`; packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix -- skip `fell` for a further host.
  Caught-by: packages/lagrange_host/test/loop_host_mix_test.exs -- `deployment/FR-1677/S3` (the seat runs at 80%) and `coding-loop/FR-1919/S6` (no `build:fallback:gate@second` line, no log row).
  Verify: as 1.1.
- [x] 1.4 The role writes the host list, `LAGRANGE_MIX_CPU_CEIL_PCT`, `LAGRANGE_MIX_LOCAL_SLOTS` and `LAGRANGE_MIX_SLOT_DIR` to `templates/lagrange-mix.env.j2`, the ceiling to `templates/lane-gate.env.j2`, and the slot directory's tmpfiles rule in `tasks/nobuild.yml`; defaults 80, empty slots and `/run/lagrange-mix` in `defaults/main.yml`. {tokens: 10000} {tier: standard}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/templates/lagrange-mix.env.j2 -- write only the first host.
  Caught-by: packages/lagrange_host/test/loop_host_mix_test.exs -- `deployment/FR-1676/S5` (the two-host line).
  Verify: as 1.1.
- [x] 1.5 A fallback run here fetches and uses the deps of its tree's `mix.lock` in `LAGRANGE_MIX_CACHE/REPO/deps-LOCK` (one `deps.get` per lock and directory, under that directory's flock), overriding a caller's `MIX_DEPS_PATH`; `room_here` first removes the shim's own `stale-*` and `*.part` cache directories older than an hour. Evidence: the proof of main cc9263a7 fell back to 130 and stopped on "lock mismatch" in a stale shared deps directory. {tokens: 15000} {tier: standard}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix -- keep the caller's `MIX_DEPS_PATH` for the run; drop the `reclaim` call of `room_here`.
  Caught-by: packages/lagrange_host/test/loop_host_mix_test.exs -- `coding-loop/FR-1919/S7` (the shared deps path is logged) and `coding-loop/FR-1919/S8` (the old `.part` directory stays).
  Verify: as 1.1.
- [x] 1.6 `admit_here` lets `gatehouse.seat.prune` run with neither room nor slot. Evidence: the daily cleanup of 130 timed out after an hour on 2026-12-24 ("all 4 fallback slots") and 2026-12-25 ("/tmp has 6690 MB free, under the floor of 8192 MB") while the disk filled to 98%. {tokens: 5000} {tier: standard}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix -- drop `makes_room` from `admit_here`.
  Caught-by: packages/lagrange_host/test/loop_host_mix_test.exs -- `coding-loop/FR-1919/S9` (exit 75, "waited 0 s for a seat").
  Verify: as 1.1.
- [x] 1.7 `room_here` holds a run while `MemAvailable` is under `LAGRANGE_MIX_MEM_FLOOR_KB` (8 GB). Evidence: on 178 the kernel killed 15 test runs of one lane account from 2026-12-27 to 2026-12-28, six of them within two hours at over five hours of CPU, on a host whose memory and swap were full; the room test read only CPU and disk. {tokens: 8000} {tier: standard}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix -- drop the memory test of `room_here`.
  Caught-by: packages/lagrange_host/test/loop_host_mix_test.exs -- `coding-loop/FR-1919/S10` (the run falls back with 8191 MB available).
  Verify: as 1.1.
- [x] 1.8 The wait line, the fallback line and the log row of `lagrange-mix` carry each check host's own refusal, and one refusal is one row of the log. Evidence: `build-fallback.log` of dev2bel on 178 on 2026-12-29 held 1268 lines, 112 of them the second and third line of git's "ambiguous argument" message, and each row named the first host alone, without its reason. {tokens: 8000} {tier: standard}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix -- keep the first host's reason alone in `pwhy`; log `$1` and the whole `bundle.err` as they are.
  Caught-by: packages/lagrange_host/test/loop_host_mix_test.exs -- `coding-loop/FR-1919/S11` (no second host in the wait line) and `coding-loop/FR-1919/S12` (three lines in the log).
  Verify: as 1.1.

## 2. The routing-fault alert (`coding-loop/FR-1920`)

- [x] 2.1 `Lagrange.Loop.HealthPass.Units` raises `build:fallback:130` only for a fallback beam while the first check host has a free seat; the log rows alone raise nothing; `lagrange-health-units` asks the first host of `LAGRANGE_MIX_HOST`. {tokens: 10000} {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/health_pass/units.ex -- drop the `fallback_finding(_rows, [])` clause.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/health_pass_test.exs -- `coding-loop/FR-1920/S3` (a `build:fallback:130` while every seat is busy).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH=../../deps mix test test/lagrange/loop/health_pass_test.exs` green on 178.

## 3. Gates and the hosts

- [x] 3.1 {no-behavior: gate runs; no logic} Run `mix openspec.check`, `openspec validate admit-a-fallback-run-under-a-cpu-ceiling --strict` and the lane's precommit gate. Verify each exits 0. {tokens: 10000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
- [ ] 3.2 {later: verify-finished-changes-on-their-hosts} {needs: person} {no-behavior: a converge} After landing, converge 130 and 178 (the orchestrator): 130 gets ceiling 80 and 4 slots from the defaults; the agents' hosts list 130 after their primary in `lagrange_loop_check_hosts`; drop the lanes' fake load file. {after: 1.4} {tokens: 5000} {tier: standard}
