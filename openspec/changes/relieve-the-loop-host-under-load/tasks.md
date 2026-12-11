## 1. The overflow (`testing/FR-9162`)

- [ ] 1.1 Write `testing/FR-9162/S1` to `S4` in `packages/lagrange_host/test/lane_run_test.exs`; make `lagrange-lane-run` ask the hosts of `LANE_RUN_HOST` in order, a further one with `--fallback`, and `lane-run.env.j2` write every check host. Verify `lagrange-lane-run lagrange files:packages/lagrange_host/test/lane_run_test.exs` green and `shellcheck` clean. {tokens: 20000}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-run -- `--fallback` left out for a further host
  Caught-by: packages/lagrange_host/test/lane_run_test.exs -- `testing/FR-9162/S1` (the second ask lacks `--fallback`)

## 2. Busy-wait off (`deployment/FR-2637`)

- [ ] 2.1 Write `deployment/FR-2637/S1` and `S2` in `packages/lagrange_host/test/loop_host_busy_wait_test.exs`; add `ERL_AFLAGS` to both exec branches of `lagrange-as.j2` and install `files/lagrange-busy-wait.sh` to `/etc/profile.d` from `loop_host/tasks/main.yml`. Verify the file green. {tokens: 15000}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/toolchain/templates/lagrange-as.j2 -- the `+sbwt` guard dropped, so `+sbwt short` gains the flags
  Caught-by: packages/lagrange_host/test/loop_host_busy_wait_test.exs -- `deployment/FR-2637/S1`

## 3. The queue's wall time (`testing/FR-9163`)

- [ ] 3.1 Write `testing/FR-9163/S1` and `S2` in `packages/gatehouse/test/gatehouse/heavy_wall_test.exs`; `Gatehouse.HeavyRun.Queue.enqueue/2` records `heavy: [wall_s:]` (14400) as `timeout_ms` when the enqueuer gives none. Verify the file green. {tokens: 15000}
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/queue.ex -- the default left out, `timeout_ms` nil
  Caught-by: packages/gatehouse/test/gatehouse/heavy_wall_test.exs -- `testing/FR-9163/S1` (the run never ends; `wait` times out)

## 4. Gates and the hosts

- [ ] 4.1 {no-behavior: gate runs; no logic} Run `mix openspec.check`, `openspec validate relieve-the-loop-host-under-load --strict` and the lane's precommit. Verify each exits 0. {tokens: 8000}
- [ ] 4.2 {needs: person} {no-behavior: a converge} After landing, converge 178 and 130 (`loop_host`, `toolchain`), so 178's entry knows `--fallback` and each account's `lane-run.env` lists both hosts; then measure 178's load net of steal and 130's CPU for a day in `docs/agents/measurements.md`. {after: 4.1} {tokens: 5000}
