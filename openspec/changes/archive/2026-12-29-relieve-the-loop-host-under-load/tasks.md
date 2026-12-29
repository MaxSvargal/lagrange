## 2. Busy-wait off (`deployment/FR-2639`)

- [x] 2.1 Write `deployment/FR-2639/S1` and `S2` in `packages/lagrange_host/test/loop_host_busy_wait_test.exs`; add `ERL_AFLAGS` to both exec branches of `lagrange-as.j2` and install `files/lagrange-busy-wait.sh` to `/etc/profile.d` from `loop_host/tasks/main.yml`. Verify the file green. {tokens: 15000} {tier: standard}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/toolchain/templates/lagrange-as.j2 -- the `+sbwt` guard dropped, so `+sbwt short` gains the flags
  Caught-by: packages/lagrange_host/test/loop_host_busy_wait_test.exs -- `deployment/FR-2639/S1`

## 3. The queue's wall time (`testing/FR-9163`)

- [x] 3.1 Write `testing/FR-9163/S1` and `S2` in `packages/gatehouse/test/gatehouse/heavy_wall_test.exs`; `Gatehouse.HeavyRun.Queue.enqueue/2` records `heavy: [wall_s:]` (14400) as `timeout_ms` when the enqueuer gives none. Verify the file green. {tokens: 15000} {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/queue.ex -- the default left out, `timeout_ms` nil
  Caught-by: packages/gatehouse/test/gatehouse/heavy_wall_test.exs -- `testing/FR-9163/S1` (the run never ends; `wait` times out)

## 4. Gates and the hosts

- [x] 4.1 {no-behavior: gate runs; no logic} Run `mix openspec.check`, `openspec validate relieve-the-loop-host-under-load --strict` and the lane's precommit. Verify each exits 0. {tokens: 8000} {tier: gate}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
- [x] 4.2 {needs: person} {no-behavior: a converge} After landing, converge 178 and 130 (`loop_host`, `toolchain`), so 178's entry knows `--fallback` and each account's `lane-run.env` lists both hosts; then measure 178's load net of steal and 130's CPU for a day in `docs/agents/measurements.md`. {after: 4.1} {tokens: 5000} {tier: mechanical} {no-behavior: moved to verify-finished-changes-on-their-hosts}
