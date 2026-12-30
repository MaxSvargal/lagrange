## 1. One overrun, one run (target: 1 unit ended per memory overrun)

- [x] 1.1 Judge `lagrange-runs.slice` and not the user manager, order the slice's units for a kill, and class a collected unit's oom end as the platform's (`deployment/FR-9391`, `coding-loop/FR-12291`). {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/crashes.ex -- drop the 'oom-kill' pattern
  Caught-by: packages/lagrange_loop/test/lagrange/loop/platform_crash_test.exs "a collected unit that memory pressure ended is a platform end": left nil, right "platform"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/limits.ex -- drop `OOMScoreAdjust=500` from `unit_args/0`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_slice_test.exs "a run unit lives in the run slice and the watch unit does not": the call lacks `-p OOMScoreAdjust=500`
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/slices.yml -- drop the user manager's drop-in; S1 of `loop_host_watch_floor_test.exs` fails (not run: a local play refuses on 178).
- [x] 1.2 Refuse a lane-gate claim without room in the slice (`deployment/FR-9392`). {tier: standard}
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- count `inactive_file` as used in `slice_short`; S1 of `loop_host_lane_gate_mem_pressure_test.exs` refuses at 10144 MB (seen on the extracted function; the test is not run: a local play refuses on 178).
- [x] 1.3 Start answers and loops by one reading of the host's memory, answers first (`coding-loop/FR-12466`). {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- `deliveries/5` takes the free turns and not the starts the memory pays for
  Caught-by: packages/lagrange_loop/test/lagrange/loop/delivery_share_test.exs -- the host's memory pays for the answers first, then for the loops
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- the loops get the whole payment, not what the answers left
  Caught-by: packages/lagrange_loop/test/lagrange/loop/delivery_share_test.exs -- the host's memory pays for the answers first, then for the loops
- [x] 1.4 Count the growth that each loop, answer, lane and seat run in the slice still owes (`testing/FR-12282`, `deployment/FR-9392/S3`). {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/room.ex -- `fits/2` leaves out the growth still due
  Caught-by: packages/gatehouse/test/gatehouse/heavy_run/room_group_test.exs -- the growth still due is counted the same for a loop, an answer, a lane and a seat; the refusal names what is still due
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/room.ex -- an answer is a kind of its own, not a turn
  Caught-by: packages/gatehouse/test/gatehouse/heavy_run/room_group_test.exs -- the growth still due is counted the same for a loop, an answer, a lane and a seat
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/room.ex -- the peak of a kind is its largest unit, not the median
  Caught-by: packages/gatehouse/test/gatehouse/heavy_run/room_group_test.exs -- the growth still due is counted the same for a loop, an answer, a lane and a seat
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- leave `units_due` out of `slice_short`; S3 of `loop_host_lane_gate_mem_pressure_test.exs` names 0 MB still due (not run: the test needs Ansible on Linux; the function alone gave 1436, 3900, 1650 and 1169 MB on a Mac for the rows of `room_group_test.exs`).
- [x] 1.5 Open one inbox item for a loop or answer unit that holds more than the floor (`coding-loop/FR-12465`). {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- the item opens for every unit over the floor, another repository's and a lane too
  Caught-by: packages/lagrange_loop/test/lagrange/loop/delivery_share_test.exs -- a unit that outgrew the floor is one inbox item until it shrinks
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- the item stays open once the unit shrank
  Caught-by: packages/lagrange_loop/test/lagrange/loop/delivery_share_test.exs -- a unit that outgrew the floor is one inbox item until it shrinks

## 2. On the host

- [ ] 2.1 {needs: host 178} Run the `:local_play` tests of `loop_host_watch_floor_test.exs` and `loop_host_lane_gate_mem_pressure_test.exs` on a host that is not converged. {after: 1.2} {no-behavior: test run} {tier: standard}
- [ ] 2.2 {needs: host 178} After a converge, `systemctl show user@1000.service -p ManagedOOMMemoryPressure` prints `auto`, `oomctl` lists `lagrange-runs.slice` at 60 % and not `user@1000.service`, and the next overrun ends one unit. {after: 2.1} {no-behavior: a measurement} {tier: standard}
- [ ] 2.3 {needs: host 178} One day after a converge and a restart of both watches, count the units that ended by `oom-kill`, split into lanes at their own `MemoryMax` and the rest, against 46 on 2026-12-30. {after: 2.2} {no-behavior: a measurement} {tier: standard}
