## 1. Split the handback

- [x] 1.1 Write `testing/FR-1210/S1` and `S2` first in `packages/gatehouse/test/gatehouse/handback_test.exs`, red while the handback runs `mix gatehouse.run prepush --json`. Then pick the fast command from the host setting in `Gatehouse.Handback`. Verify S1, S2 and the handback tests. {tokens: 30000}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH=../../deps mix test test/gatehouse/handback_test.exs test/mix/tasks/gatehouse_handback_test.exs` passes 10 tests, `testing/FR-1210/S1` and `S2` among them.
  Fault-injection: packages/gatehouse/lib/gatehouse/handback.ex -- changed `command(host)` to return the prepush argv whatever the host
  Caught-by: packages/gatehouse/test/gatehouse/handback_test.exs -- "testing/FR-1210/S1 with a loop host the workstation runs only the fast checks"
- [x] 1.2 Write `testing/FR-1211/S1` and `S2` first in the same file with a host seam. Then start, wait, import and record the verdict. Verify S1, S2. {tokens: 30000}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH=../../deps mix test test/gatehouse/handback_test.exs test/mix/tasks/gatehouse_handback_test.exs` passes 15 tests, `testing/FR-1211/S1` and `S2` among them.
  Fault-injection: packages/gatehouse/lib/gatehouse/handback.ex -- changed the `{:pending, reason, commands}` branch of `heavy/5` to record `ok` with no commands
  Caught-by: packages/gatehouse/test/gatehouse/handback_test.exs -- "testing/FR-1211/S2 an unreachable host leaves pending-heavy and names the commands"
