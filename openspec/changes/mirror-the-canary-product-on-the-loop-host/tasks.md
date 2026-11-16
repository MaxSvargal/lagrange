## 1. Fill the mirror

- [ ] 1.1 Write `deployment/FR-347/S1` and `S2` first in `packages/lagrange_host/test/loop_host_mirror_source_test.exs`, red while the role never writes a ref. Then add the `source`/`ref` fetch to `mirrors.yml` and validate the keys in `LoopRows`. Verify S1, S2. {tokens: 30000}
- [ ] 1.2 Write `deployment/FR-348/S1` and `S2` first in the same file. Then make the task report `changed` only on a moved pin and keep refs on failure. Verify S1, S2. {tokens: 30000}
