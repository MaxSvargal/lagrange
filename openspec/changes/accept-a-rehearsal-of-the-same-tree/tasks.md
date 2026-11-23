## 1. Step (`coding-loop/FR-1497`)

- [x] 1.1 Write `coding-loop/FR-1497/S1` and `S2` first in `ops/test`, red on the base. Then look up the committed tree in every recorded rehearsal before naming a change stale. Oracle: judging only the change's own record keeps S1 red. {tokens: 20000}
  Verify: `mix test test/gates/loop_rehearsal_test.exs` (in ops) passes, S1 red on the base.
  Fault-injection: only the change's own record read
  Caught-by: coding-loop/FR-1497/S1

## 2. Gates

- [x] 2.1 `mix precommit` green; `mix openspec.check` clean. {tokens: 5000}
