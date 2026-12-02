## 1. The lane ends what it started

- [x] 1.1 Write `testing/FR-1522/S1` and `S2` first in `packages/gatehouse/test/gatehouse/tests/watch_leftover_test.exs`. Each runs `Gatehouse.Tests.Watch.cmd/3` on a small `elixir -e` script that opens a port on `sh -c` and exits without closing it, and kills by group in `on_exit` whatever the test itself started, so the test leaks nothing when red. S2 also starts its own unrelated `sleep 60` outside the lane and asserts it still runs. Both are red on the base, where the `sh` outlives `cmd/3`. Then give the lane's env `GATEHOUSE_LANE_RUN` in `lib/gatehouse/tests/lanes.ex`, keep each sampled pid with its start time in `lib/gatehouse/tests/watch.ex`, and end the leftovers after the exit by design D1 and D2. Fault-injection plan: find leftovers by the marker only; S2's `env -i` child stays. Second: end by pid only; the `sleep` under S1's loop stays in its group. Oracle: a sweep of every process of the account with that command ends S2's unrelated `sleep` and fails S2. {tokens: 45000}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/tests/watch_leftover_test.exs test/gatehouse/tests/watch_test.exs` green; S1 and S2 red on the base.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/watch.ex -- drop `same ++` in end_leftovers/3 so only marked pids are ended (planned; the lane ran no tests)
  Caught-by: packages/gatehouse/test/gatehouse/tests/watch_leftover_test.exs -- "a leftover with its environment cleared is still found"

## 2. The leftover fails the step

- [x] 2.1 After 1.1, write `testing/FR-1523/S1` and `S2` first in the same file, through `Gatehouse.Tests.Lanes.run/3` on a fixture app with one lane, as the unclean-checkout cases of `testing/FR-905` do. S1 is red on the base (the step passes). Then return the leftovers from `Watch.cmd/3` and add them to the unclean report of `Lanes` by design D3. Fault-injection plan: report the leftover but keep the step green; S1's raise is missing. Second: report the pid only; S1's assertion on the working directory fails. Oracle: a report built before the sweep of 1.1 names S2's process, which its own `on_exit` ends, and fails S2. {tokens: 30000}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/tests/watch_leftover_test.exs test/gatehouse/tests/lanes_test.exs` green.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- drop `leftovers([]) ++` from `left` so the leftover is reported nowhere (planned; the lane ran no tests)
  Caught-by: packages/gatehouse/test/gatehouse/tests/watch_leftover_test.exs -- "a green lane with a leftover fails by name"

## 3. Document and record

- [ ] 3.1 Describe the lane's end sweep and the leftover report in the test lanes part of `docs/agents/testing.md`, add a `packages/gatehouse/CHANGELOG.md` entry, and add the 2026-11-24 table of design.md, Evidence, to `docs/agents/measurements.md` as `MEASURED 2026-11-24`. Verify: both sections are there. {tokens: 6000} {no-behavior: documentation}
