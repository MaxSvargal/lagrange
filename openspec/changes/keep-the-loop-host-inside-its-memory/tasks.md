## 1. Limit, slice, record

- [ ] 1.1 Write `coding-loop/FR-321/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/limits_memory_test.exs`, red while the default is the core count and `room/1` counts one watch's loops. Then derive the default in `Lagrange.Loop.Limits` and count host-wide units in `Watch`. Verify S1, S2.
- [ ] 1.2 Write `deployment/FR-349/S1` and `S2` first in `packages/lagrange_host/test/loop_host_runs_slice_test.exs`. Then add `lagrange-runs.slice.j2`, the `slices.yml` task and `--slice` in the `systemd-run` call. Verify S1, S2.
- [ ] 1.3 Write `coding-loop/FR-322/S1` first in `packages/lagrange_loop/test/lagrange/loop/status_oom_test.exs`. Then record the event and count it in `health_metrics/3`. Verify S1.
