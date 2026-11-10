## 1. The server proof

- [ ] 1.1 Write `deployment/FR-257/S2` first in `packages/lagrange_host/test/loop_host_prepush_test.exs` (the stub `mix` logs `GATEHOUSE_KEEP_GOING`); red while the unit sets none. Then pass `GATEHOUSE_KEEP_GOING` from `PREPUSH_KEEP_GOING` (default 1) in `lagrange-prepush`, write it in `prepush.env.j2` and default `lagrange_loop_keep_going: 1`. Verify `mix test test/loop_host_prepush_test.exs` in `packages/lagrange_host`.
  {no-behavior: loop host configuration; the lanes' keep-going mode is `testing/FR-1073`'s}
