## 1. The seat (`testing/FR-1346`)

- [x] 1.1 Write `testing/FR-1346/S1` to `S3` first in `packages/gatehouse/test/gatehouse/heavy_seat_test.exs` over a temp state directory, a stub load reader and seeded history rows and `gate_run` events; S1 red on the base, where no `seat` task exists. Then add `Gatehouse.HeavyRun.Seat` (name, CPUs with the cgroup bound, `load/0`, the ceiling of design D5, `record/2`, `duration/2` and the report of D1 and D2), the ticket `kind`, the history row at each run's end, and `mix gatehouse.heavy seat [--json]`. Verify S1 to S3, `heavy_queue_test.exs` and `heavy_wait_test.exs`. Oracle: a mean in place of the median reports S1 at 1626 s. {tokens: 60000}
Verified: `heavy_seat_test.exs` (FR-1346 S1 to S3), `heavy_queue_test.exs` and `heavy_wait_test.exs` green.
Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/seat.ex -- `duration/2` takes the mean of the last 5 green rows, not the median.
Caught-by: `packages/gatehouse/test/gatehouse/heavy_seat_test.exs` (FR-1346/S1 fails, 7 of 8 pass).

## 2. Admission and routing (`testing/FR-1348`, `testing/FR-1347`)

- [x] 2.1 After 1.1, write `testing/FR-1348/S1` and `S2` first in `packages/gatehouse/test/gatehouse/heavy_seat_test.exs`, and `S3` in `packages/gatehouse/test/gatehouse/gate_slot_test.exs`; S1 red on the base, where a free seat admits at any load. Then add the ceiling check to the admitter and its `status` line, the 30 s re-pass while the head waits on load, the ceiling in `Gatehouse.GateSlot` (with the empty-pool exception) and in `Offload.loaded/2` (design D5, D6). Verify S1 to S3 and `gate_slot_test.exs`. Oracle: comparing the load with the CPU count, not the ceiling, admits S1 at load 20 and at 40 alike. {tokens: 50000}
Verified: `heavy_seat_test.exs` (FR-1348 S1 and S2) and `gate_slot_test.exs` (FR-1348/S3) green.
Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/queue.ex -- the admission compares the load with `Seat.cpus()`, not the ceiling.
Caught-by: `packages/gatehouse/test/gatehouse/heavy_seat_test.exs` (FR-1348/S1 fails, 7 of 8 pass).
- [x] 2.2 After 2.1, write `testing/FR-1347/S1` to `S4` first in `packages/gatehouse/test/gatehouse/heavy_route_test.exs` with two seats in one test, the remote one a stub `ssh` on `PATH` that answers from a second temp state directory; S1 red on the base, where no route exists. Then add `Seat.route/2` (design D3), the `routed` state and its runner over the bundle transport moved out of `Offload` into a module both call (D4), the transport history row, `heavy: [seats:]` with its `handback:` default (D10) and the decision line. Verify S1 to S4, `heavy_queue_test.exs`, `heavy_wait_test.exs` and `gate_slot_test.exs`. Oracle: an expected finish that ignores the queued runs ahead keeps S2 on the local seat (790 s plus the held run against 1540 s). {tokens: 80000}
Verified: `heavy_route_test.exs` (FR-1347 S1 to S4 and the decision tests), `heavy_queue_test.exs`, `heavy_wait_test.exs` and `gate_slot_test.exs` green. S2's held run is 700 s in, so the oracle flips it: 880 s without the three queued ahead against 1540 s, 3250 s with them.
Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/route.ex -- `decide/4` passes no runs ahead to the local `finish/4`.
Caught-by: `packages/gatehouse/test/gatehouse/heavy_route_test.exs` (FR-1347/S2 fails, 5 of 6 pass).

## 3. The host (`deployment/FR-422`)

- [x] 3.1 After 2.2, write `deployment/FR-422/S1` in `packages/lagrange_host/test/loop_host_lane_gate_test.exs` and `S2` in `packages/lagrange_host/test/loop_host_prepush_queue_test.exs` with the rendered scripts and stubbed `systemd-run` and `mix`, and `S3` in `packages/gatehouse/test/gatehouse/heavy_pull_test.exs`; S1 red on the base, where a second argument is refused. Then add the `GATE` argument to `lagrange-lane-gate` (running inside `mix gatehouse.heavy`, the ceiling for the idle-core refusal), the host-seat enqueue to `lagrange-prepush`, and `claim`, `renew` and `settle` to `Gatehouse.HeavyRun.Queue` and `mix gatehouse.heavy`. Verify S1 to S3, `loop_host_lane_gate_test.exs` and `loop_host_prepush_test.exs`. Oracle: `settle` without the state check ends an `ended` ticket a second time in S3. {tokens: 60000}
Verified: `heavy_pull_test.exs` (FR-422/S3) green; the `lagrange_host` tests (S1, S2) need ansible and run in 6.1 through `mix test.tiers` on dev1.
Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/queue.ex -- the claim, renew and settle transition takes a ticket in any state.
Caught-by: `packages/gatehouse/test/gatehouse/heavy_pull_test.exs` (FR-422/S3 fails, 3 of 4 pass).

## 4. The overload rerun (`testing/FR-1349`)

- [x] 4.1 After 2.2, write `testing/FR-1349/S1` to `S3` first in `packages/gatehouse/test/gatehouse/gates_overload_test.exs` with stub steps, a stub load reader that rises during one step, and the remote seat of 2.2's test; S1 red on the base, where the step is failed at once. Then add the sampler, `load_max` on `Result` and `gate_step`, `Gatehouse.Gates.Overload.rerun/3`, the `:overload` kind in the verdict rule and report line, and the `step_overload` event (design D7). Verify S1 to S3, `gates_test.exs` and `gates_cheap_stop_test.exs`. Oracle: rerunning on the seat the step failed on regardless of its load passes S1 against a stub that fails while loaded, so S1's stub fails on any seat over its ceiling. {tokens: 70000}
Verified: `gates_overload_test.exs` (FR-1349 S1 to S3), `gates_test.exs` and `gates_cheap_stop_test.exs` green.
Fault-injection: packages/gatehouse/lib/gatehouse/gates/overload.ex -- the rerun goes to the seat the step failed on, whatever its load.
Caught-by: `packages/gatehouse/test/gatehouse/gates_overload_test.exs` (FR-1349/S1 and S2 fail, 1 of 3 pass).

- [x] 4.2 After 4.1, write a test first in `packages/gatehouse/test/gatehouse/gates_test.exs` that reruns a gate task in its declared env through a stub `mix` recording its argv, with the step name `proposal checks`; red on the base, where the rerun joins the argv into a shell line and `mix gatehouse.step` on dev1 answered `no step "proposal"`. Then run the rerun of `Gatehouse.Gates.in_gate_env/4` as its argv, never through a shell. Verify the test, `gates_test.exs`, `step_run_test.exs` and `gates_overload_test.exs`. {tokens: 20000}
Verified: `gates_test.exs` (28 tests), `step_run_test.exs` and `gates_overload_test.exs` green.
Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex -- `rerun_in/2` joins the argv with spaces and runs it through `Mix.shell().cmd/2`, as the base did.
Caught-by: `packages/gatehouse/test/gatehouse/gates_test.exs` (`Gatehouse.Gates/gate-tasks-rerun-with-each-argument-whole` fails: the stub reads `proposal` and `checks` as two arguments).

## 5. The pull (`testing/FR-1350`)

- [x] 5.1 After 3.1, write `testing/FR-1350/S1` to `S3` first in `packages/gatehouse/test/gatehouse/heavy_pull_test.exs` with the two-seat stub of 2.2 and a bare repository as the `server` remote; S1 red on the base, where nothing pulls. Then add the pull pass at each admitter pass and `mix gatehouse.heavy pull`, the lease and its lapse in the remote admitter, the throwaway worktree run, `settle` with the imported pass row, and `mix gatehouse.heavy seat --install` writing the `launchd` agent on macOS (design D8, D9). Verify S1 to S3 and `heavy_reboot_test.exs`. Oracle: a lapse that appends the ticket at the end of the queue, not its first place, fails S2. {tokens: 70000}
Verified: `heavy_pull_test.exs` (FR-1350 S1 to S3) and `heavy_reboot_test.exs` green.
Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/queue.ex -- a lapsed lease gives the ticket a new enqueue time, so it goes to the end of the queue.
Caught-by: `packages/gatehouse/test/gatehouse/heavy_pull_test.exs` (FR-1350/S2 fails, 3 of 4 pass).
- [x] 5.2 After 5.1, write `testing/FR-1353/S1` and `S2` first in `packages/gatehouse/test/gatehouse/heavy_toolchain_test.exs` over the queue fixture, a `mise.toml` pin the enqueuer does not run and a stub `mise` on the PATH. Then run the toolchain check of `Gatehouse.Preflight.Mise` in `Gatehouse.HeavyRun.Queue.enqueue/2` before the ticket, exit 75 from `mix gatehouse.heavy` and the pull, and start the admitted run under `mise exec --` in `Gatehouse.HeavyRun.Queue.Runner`. Verify S1 and S2 and `heavy_queue_test.exs`. {tokens: 20000}
Verified: S1 and S2 pass in 7.5 s; the Mac prepush ticket 1794910175617208-811a had waited 1946 s and then failed its preflight on erlang 29.0.6 and node v25.9.0 against the pins.
Fault-injection: the enqueue ignores the toolchain check; the runner starts the command without `mise exec --`.
Caught-by: testing/FR-1353/S1 (exit 0 and a ticket); testing/FR-1353/S2 (no `mise-stub exec --` line).


## 6. On the seats

- [ ] 6.1 {person: person/001-converge-dev1-and-install-the-mac-pull-agent.md} After 3.1, converge dev1's `loop_host` role from the lane's tree (`mix host.converge` for dev1 in check mode, then apply), and install the pull agent on the Mac with `mix gatehouse.heavy seat --install`. Verify `ssh dev1 lagrange-lane-gate lagrange prepush < /dev/null` exits 2 naming the missing bundle, not the argument, and `mix gatehouse.heavy seat --json` answers on both seats. {no-behavior: host wiring graded by 3.1's tests} {tokens: 15000} {tier: standard}
- [ ] 6.2 {no-behavior: a measurement; its result edits docs/agents/measurements.md} After 6.1, enqueue three lane prepushes on the Mac while it runs other lanes, and record MEASURED in `docs/agents/measurements.md`: each run's routing line, its seat, its wall time from enqueue to verdict, the load ceiling and highest load of each seat, any `ENVIRONMENT (overload)` step, and the minutes a seat sat idle beside a queue. Verify the rows name both seats. {tokens: 20000} {tier: standard}

## 7. Gates

- [ ] 7.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate route-heavy-runs-to-the-seat-that-finishes-first --strict`, then `mix gatehouse.heavy enqueue -- mix prepush` and wait on it. Verify each exits 0. {tokens: 15000} {tier: standard}
