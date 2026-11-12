## 1. Limit, slice, record

- [x] 1.1 Write `coding-loop/FR-321/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/limits_memory_test.exs`, red while the default is none and `room/1` counts one watch's loops. Then derive the default in `Lagrange.Loop.Limits` from cores, the run slice's `MemoryMax` or the host's memory and the profile's `run_memory`, and count host-wide run units in `Watch`. Verify S1 to S3.
  Verify: `packages/lagrange_loop/test/lagrange/loop/limits_memory_test.exs` passes, keyed `coding-loop/FR-321/S1` to `S3`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- `in_flight/2` counted `0 * MapSet.size(units)` other units
  Caught-by: packages/lagrange_loop/test/lagrange/loop/limits_memory_test.exs -- "two watches share the limit"
  Result: dropping the `slice_memory/1` read in `limits.ex` failed "the run slice's MemoryMax binds before the host's memory"; `min` became `max` in `default/1` failed "memory binds the default".
- [ ] 1.2 Write `deployment/FR-349/S1` first in `packages/lagrange_host/test/loop_host_runs_slice_test.exs`, and `S2` and `S3` in `packages/lagrange_loop/test/lagrange/loop/watch_slice_test.exs`. Then add `lagrange-runs.slice.j2`, the `slices.yml` task, `--slice` in the run unit's `systemd-run` call and the staging `prepush` in its own scope unit. Verify S1 to S3.
- [ ] 1.3 Write `coding-loop/FR-322/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/status_oom_test.exs`. Then record the event and the item for a run unit and for the watch's own unit, and count it in `health_metrics/3`. Verify S1 and S2.
