## 1. Limit, slice, record

- [x] 1.1 Write `coding-loop/FR-321/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/limits_memory_test.exs`, red while the default is none and `room/1` counts one watch's loops. Then derive the default in `Lagrange.Loop.Limits` from cores, the run slice's `MemoryMax` or the host's memory and the profile's `run_memory`, and count host-wide run units in `Watch`. Verify S1 to S3.
  Verify: `packages/lagrange_loop/test/lagrange/loop/limits_memory_test.exs` passes, keyed `coding-loop/FR-321/S1` to `S3`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- `in_flight/2` counted `0 * MapSet.size(units)` other units
  Caught-by: packages/lagrange_loop/test/lagrange/loop/limits_memory_test.exs -- "two watches share the limit"
  Result: dropping the `slice_memory/1` read in `limits.ex` failed "the run slice's MemoryMax binds before the host's memory"; `min` became `max` in `default/1` failed "memory binds the default".
- [x] 1.2 Write `deployment/FR-349/S1` first in `packages/lagrange_host/test/loop_host_runs_slice_test.exs`, and `S2` and `S3` in `packages/lagrange_loop/test/lagrange/loop/watch_slice_test.exs`. Then add `lagrange-runs.slice.j2`, the `slices.yml` task, `--slice` in the run unit's `systemd-run` call and the staging `prepush` in its own scope unit. Verify S1 to S3.
  Verify: `packages/lagrange_host/test/loop_host_runs_slice_test.exs` passes with `--include local_play` (S1), and `packages/lagrange_loop/test/lagrange/loop/watch_slice_test.exs` passes (S2, S3).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- `"--slice", Lagrange.Loop.Limits.slice()` dropped from the run unit's `systemd-run` arguments
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_slice_test.exs -- "a run unit lives in the run slice and the watch unit does not"
  Result: the scope dropped in `staging.ex`, or the watch passing no `:scope`, failed "the staging prepush runs in its own scope unit in the run slice"; `lagrange_loop_runs_memory_max` raised to 95% in `defaults/main.yml` failed "S1 the runs slice holds both ceilings below app.slice's and settles".
  Decision: the slice name `lagrange-runs.slice` nests it under `lagrange.slice` in systemd's naming; no `MemoryLow` is set.
- [x] 1.3 Write `coding-loop/FR-322/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/status_oom_test.exs`. Then record the event and the item for a run unit and for the watch's own unit, and count it in `health_metrics/3`. Verify S1 and S2.
  Verify: `packages/lagrange_loop/test/lagrange/loop/status_oom_test.exs` passes, keyed `coding-loop/FR-322/S1` and `S2`; `loop_metrics_test.exs` passes with the new `oom_killed` key.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- the `oom-kill` check in `orphans/3` became `if false`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/status_oom_test.exs -- "a run unit's kill shows in the metrics"
  Result: the dedupe in `oom_killed/5` became `if true`, the own-journal read became `if false`, and `and oom == 0` dropped from `day/7` in `status.ex` each failed "the watch's own kill is recorded once".
  Decision: a collected unit loses its `Result`, so the journal line `Failed with result 'oom-kill'` counts too.
