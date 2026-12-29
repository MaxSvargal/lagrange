## 1. Host settings (`deployment/FR-9360`)

- [x] 1.1 Write `deployment/FR-9360/S1` to `S3` first in `packages/lagrange_host/test/loop_host_disk_io_test.exs`, red on the base, which has no `disk_io.yml`. Then add `tasks/disk_io.yml`, its defaults and its import in `tasks/main.yml` (design D1, D6). Verify the file on a host that is not converged (`:local_play`). {tier: standard}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/disk_io.yml -- without the rotational `when`, another disk takes the settings
  Caught-by: packages/lagrange_host/test/loop_host_disk_io_test.exs -- another disk takes none of them

## 2. One base export, no folder left (`deployment/FR-9361`)

- [x] 2.1 Write `deployment/FR-9361/S1` first in `packages/gatehouse/test/gatehouse/bookkeeping/at_base_test.exs`, red on the base. Then key the export of `Gatehouse.Bookkeeping.AtBase` by the commit, not the checkout, and stream it without an archive file. {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/bookkeeping/at_base.ex -- the checkout's path is in the name, or the export runs outside the lock
  Caught-by: packages/gatehouse/test/gatehouse/bookkeeping/at_base_test.exs -- two checkouts at one base export it once and leave no archive
- [x] 2.2 Write `deployment/FR-9361/S2` first in `packages/lagrange_test_kit/test/lagrange_test_kit/config_folder_test.exs`, red on the base. Then remove the folder at the end of the VM and name it to `lagrange-scratch`. {tier: standard}
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit.ex -- no removal of the folder at the end of the VM
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/config_folder_test.exs -- a run's configuration folder is gone once its VM ends

## 3. Seat admission on IO (`deployment/FR-9362`)

- [x] 3.1 Write `deployment/FR-9362/S1` and `S2` first in `loop_host_lane_gate_disk_io_test.exs` and `S3` in `packages/gatehouse/test/gatehouse/heavy_run/room_test.exs`. Then add `LANE_GATE_IO_FULL` to the settings and `io_pressed` to the claim and the heavy queue's wait (design D3, D4). Verify both files. {tier: standard}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- io_pressed compares with > in place of >=
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_disk_io_test.exs -- S1 IO pressure at the bound refuses

## 4. Lane prep's bound

- [x] 4.1 {no-behavior: a check of an existing bound} Lane prep's IO bound of 35 (`Gatehouse.HeavyRun.Room`, hotfix `7d5e70f3ede`) stays above the seats' 30, so it still fits once seats are IO-admitted; `deployment/FR-9362/S3` pins it. Verify `room_test.exs`. {tier: standard}

## 5. Gates and measurement

- [x] 5.1 {no-behavior: gate runs} Run `mix gatehouse.openspec.check`, `openspec validate cut-a-loop-hosts-writes-on-a-rotational-disk --strict` and the lane gate. Verify each exits 0. {tier: standard}
  Verified: `mix precommit` ran on 2026-12-29 on tree 7a2f90ce1de6, which holds this change: every step passed or warned but `rule_checks` (two rule lines of `main`, since marked) and `shellcheck` (its binary was not on the PATH), and both passed when run again on tree 035c6baae6d4. On that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions. The lane gate on the check host stopped at `readonly`, silent past 900 s, before its later steps: a full run there moved to task 49.1 of `verify-finished-changes-on-their-hosts`.
- [x] 5.2 Record MEASURED in design.md: IO pressure `full avg60`, jbd2 and seat write MB/s, against 2026-12-20. {tier: deep} {no-behavior: moved to docs/agents/measurements.md}
