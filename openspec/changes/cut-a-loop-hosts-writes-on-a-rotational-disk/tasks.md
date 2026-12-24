## 1. Host settings (`deployment/FR-9360`)

- [ ] 1.1 Write `deployment/FR-9360/S1` to `S3` first in `packages/lagrange_host/test/loop_host_disk_io_test.exs`, red on the base, which has no `disk_io.yml`. Then add `tasks/disk_io.yml`, its defaults and its import in `tasks/main.yml` (design D1, D6). Verify the file on a host that is not converged (`:local_play`). {tier: standard}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/disk_io.yml -- without the rotational `when`, another disk takes the settings
  Caught-by: packages/lagrange_host/test/loop_host_disk_io_test.exs -- another disk takes none of them

## 2. Seat builds in memory (`deployment/FR-9361`)

- [ ] 2.1 Write `deployment/FR-9361/S1` to `S3` first in `packages/lagrange_host/test/loop_host_lane_gate_disk_io_test.exs`, red on the base, where `_build` stays on disk. Then add the tmpfs mount to `disk_io.yml`, `LANE_GATE_BUILD_TMPFS` and `LANE_GATE_BUILD_MARGIN_MB` to the settings, `place_build` and `mend_build` to `lagrange-lane-gate`, and the dangling-link cleanup to the first seat's setup (design D2, D5). Verify the file on a host that is not converged. {tier: standard}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- build_lru without the live-lock skip removes a held build
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_disk_io_test.exs -- S3 a held one stays

## 3. Seat admission on IO (`deployment/FR-9362`)

- [ ] 3.1 Write `deployment/FR-9362/S1` and `S2` first in `loop_host_lane_gate_disk_io_test.exs` and `S3` in `packages/gatehouse/test/gatehouse/heavy_run/room_test.exs`. Then add `LANE_GATE_IO_FULL` to the settings and `io_pressed` to the claim and the heavy queue's wait (design D3, D4). Verify both files. {tier: standard}
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- io_pressed compares with > in place of >=
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_disk_io_test.exs -- S1 IO pressure at the bound refuses

## 4. Lane prep's bound

- [ ] 4.1 {no-behavior: a check of an existing bound} Lane prep's IO bound of 35 (`Gatehouse.HeavyRun.Room`, hotfix `7d5e70f3ede`) stays above the seats' 30, so it still fits once seats are IO-admitted; `deployment/FR-9362/S3` pins it. Verify `room_test.exs`. {tier: standard}

## 5. Gates and measurement

- [ ] 5.1 {no-behavior: gate runs} Run `mix gatehouse.openspec.check`, `openspec validate cut-a-loop-hosts-writes-on-a-rotational-disk --strict` and the lane gate. Verify each exits 0. {tier: standard}
- [ ] 5.2 {later: docs/agents/measurements.md a day of 178 after the landing and a converge} Record MEASURED in design.md: IO pressure `full avg60`, jbd2 and seat write MB/s, against 2026-12-20.
