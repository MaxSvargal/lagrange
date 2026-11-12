## 1. Split the handback

- [ ] 1.1 Write `testing/FR-1210/S1` and `S2` first in `packages/gatehouse/test/gatehouse/handback_test.exs`, red while the handback runs `mix gatehouse.run prepush --json`. Then pick the fast command from the host setting in `Gatehouse.Handback`. Verify S1, S2 and the handback tests. {tokens: 30000}
- [ ] 1.2 Write `testing/FR-1211/S1` and `S2` first in the same file with a host seam. Then start, wait, import and record the verdict. Verify S1, S2. {tokens: 30000}
