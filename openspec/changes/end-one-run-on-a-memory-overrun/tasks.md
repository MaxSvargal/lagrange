## 1. One overrun, one run (target: 1 unit ended per memory overrun)

- [ ] 1.1 Judge `lagrange-runs.slice` and not the user manager, order the slice's units for a kill, and class a collected unit's oom end as the platform's (`deployment/FR-9391`, `coding-loop/FR-12291`). {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/crashes.ex -- drop the 'oom-kill' pattern
  Caught-by: packages/lagrange_loop/test/lagrange/loop/platform_crash_test.exs "a collected unit that memory pressure ended is a platform end": left nil, right "platform"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/limits.ex -- drop `OOMScoreAdjust=500` from `unit_args/0`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_slice_test.exs "a run unit lives in the run slice and the watch unit does not": the call lacks `-p OOMScoreAdjust=500`
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/slices.yml -- drop the user manager's drop-in; S1 of `loop_host_watch_floor_test.exs` fails (not run: a local play refuses on 178).
- [ ] 1.2 Refuse a lane-gate claim without room in the slice (`deployment/FR-9392`). {tier: standard}
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- count `inactive_file` as used in `slice_short`; S1 of `loop_host_lane_gate_mem_pressure_test.exs` refuses at 10144 MB (seen on the extracted function; the test is not run: a local play refuses on 178).

## 2. On the host

- [ ] 2.1 {needs: host 178} Run the `:local_play` tests of `loop_host_watch_floor_test.exs` and `loop_host_lane_gate_mem_pressure_test.exs` on a host that is not converged. {after: 1.2} {no-behavior: test run} {tier: standard}
- [ ] 2.2 {needs: host 178} After a converge, `systemctl show user@1000.service -p ManagedOOMMemoryPressure` prints `auto`, `oomctl` lists `lagrange-runs.slice` at 60 % and not `user@1000.service`, and the next overrun ends one unit. {after: 2.1} {no-behavior: a measurement} {tier: standard}
