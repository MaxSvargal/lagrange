## 1. The watch outlives the runs (`deployment/FR-9176`)

- [x] 1.1 Write `deployment/FR-9176/S1` to `S3` first in `packages/lagrange_host/test/loop_host_watch_floor_test.exs`, {tier: standard}
  then add `lagrange_loop_watch_memory_min_pct`, its sum and `lagrange_loop_watch_units` to the role defaults, the fit
  check and the floor drop-ins of `user.slice`, `user-UID.slice` and `user@UID.service` to `slices.yml`, `MemoryMin` to
  `app.slice-10-lagrange.conf.j2`, `ManagedOOMPreference=prefer` to `lagrange-runs.slice.j2`, the watch unit's
  `10-lagrange-oom.conf` to `repo.yml` (a changed one restarts the watch), and a scratch `lagrange_loop_watch_units` to
  `LoopHostCase.play/5`.
  Verify: `cd packages/lagrange_host && mix test --include local_play test/loop_host_watch_floor_test.exs`; the
  `:local_play` tier refuses on a converged host (178), so it runs in the next `mix test.tiers` on a host that is not.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/slices.yml -- the floor drop-ins written
  for `user@UID.service` only, leaving `user.slice` and `user-UID.slice` without a floor
  Caught-by: packages/lagrange_host/test/loop_host_watch_floor_test.exs:59 -- "S1 the floor of two watches holds up to
  user.slice and oomd prefers the run slice" reads no `user.slice.d/20-lagrange-watch-floor.conf`
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml -- the watch drop-in written with
  `ManagedOOMPreference=prefer`
  Caught-by: packages/lagrange_host/test/loop_host_watch_floor_test.exs:94 -- "S3 a watched loop unit is avoided by oomd
  above its floor, an unwatched one is not" finds no `ManagedOOMPreference=avoid`

## 2. No run starts into memory pressure (`deployment/FR-2638`)

- [x] 2.1 Write `deployment/FR-2638/S1` and `S2` first in {tier: standard}
  `packages/lagrange_host/test/loop_host_lane_gate_mem_pressure_test.exs`, then read `full avg10` of
  `/proc/pressure/memory` (`LAGRANGE_LANE_GATE_MEM_PRESSURE` in tests) in `lagrange-lane-gate`, refuse in `host_busy`
  over `LANE_GATE_MEM_PRESSURE` (default 10), hold a heavy `--wait` claim in the heavy queue on it, stop the filler on
  it as on `MemAvailable`, start each seat run with `ManagedOOMPreference=prefer` and `OOMScoreAdjust=500`, render the
  setting from `lagrange_loop_lane_gate_mem_pressure` and check its range in `checkouts.yml`.
  Verify: `bash -n` and `shellcheck -S warning` on the script; the functions run against fixture pressure files in a
  scratch directory: 39.12 and 10.01 refuse, 10.00 and 0.00 admit, a test that names only the load file reads no
  pressure, and the heavy wait admits once the pressure falls and exits 75 after `LANE_GATE_LOAD_WAIT_S`. The file's
  tests run in the next `mix test.tiers` on a host that is not converged.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- `mem_pressure` read
  `avg10=` of the `full` line as `avg60=`; the fixture at `full avg10=10.00` was refused at 39.00
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_mem_pressure_test.exs:182 -- "S1 memory pressure over the
  bound refuses, at the bound it runs"
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- the heavy queue waits
  on the cost alone (`heavy_wait` without `mem_pressed`)
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_mem_pressure_test.exs:230 -- "S2 the heavy run's wait on
  memory is bounded" runs the prepush at once

- [x] 2.2 Write `deployment/FR-2638/S3` in `packages/lagrange_host/test/loop_host_lane_gate_mem_pressure_test.exs` and count the pressure as 0.00 in `mem_pressed` and `measured_busy` while one unit of the slice at its own cap covers it. {tier: standard}
  Verify: the file's tests in the next `mix test.tiers` on a host that is not converged.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- the shared pressure is printed as read, whatever one unit at its own cap covers
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_mem_pressure_test.exs:234 -- "S3 a run at its own memory cap holds back no other claim"

## 3. Gates

- [x] 3.1 Run `lagrange-lane-run lagrange precommit --wait 7000` on the head and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs} {tier: gate}
  Verified: `mix precommit` ran on 2026-12-29 on tree 7a2f90ce1de6, which holds this change: every step passed or warned but `rule_checks` (two rule lines of `main`, since marked) and `shellcheck` (its binary was not on the PATH), and both passed when run again on tree 035c6baae6d4. On that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions. The lane gate on the check host stopped at `readonly`, silent past 900 s, before its later steps: a full run there moved to task 49.1 of `verify-finished-changes-on-their-hosts`.
