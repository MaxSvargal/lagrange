## Why

A product's test waits are fixed numbers written for an idle machine. The
loop runs its gates on loaded hosts: on 2026-11-22 dev1 ran at load 74.9 on
16 cores (`MEASURED 2026-11-22`, RESHER `docs/agents/measurements.md`), and
the check host 178 at 82.6 on 32. Under that load a live test misses a fixed
wait and the run reports a hang that is not there:

- RESHER staging prepush `d0d3c78c` (2026-11-21) failed on an ExUnit
  180 000 ms timeout in `ItemsLiveTest`; the same file passes on an idle host.
- RESHER precommits failed with `DBConnection` "client timed out because it
  queued and checked out the connection for longer than 15000ms", the
  default query `timeout`, and earlier with the 120 000 ms ownership timeout.
- Five more RESHER property and LiveView files hit the 180 000 ms ExUnit
  timeout the same week, each green on rerun.

Each product raises its numbers by hand after a red run (RESHER change 174
did, to 180 000 ms and 500 ms). A hand number is either too small for the
loaded host or too large for the idle one, where it hides a real hang for
minutes. The kit already knows how to bound a wait (`testing/FR-1099`) and
the run's wall clock (`testing/FR-922`); it does not know the load. Its own
defaults are fixed too: `Within.until/2` waits 1 000 ms
(`packages/lagrange_test_kit/lib/lagrange_test_kit/within.ex:24`),
`Owner.allow/3` 15 000 ms
(`packages/lagrange_test_kit/lib/lagrange_test_kit/owner.ex:47`), `start/1`
sets `assert_receive_timeout: 1_000`
(`packages/lagrange_test_kit/lib/lagrange_test_kit.ex:253`) and the watchdog
ceiling is 900 000 ms
(`packages/lagrange_test_kit/lib/lagrange_test_kit/watchdog.ex:21`).

## What Changes

- `LagrangeTestKit.Load` reads the host load once per run and keeps a factor:
  load per logical CPU, the larger of the 1 and 5 minute averages, from 1 to 8.
  An unreadable load is factor 1.
- `Load.exunit/1` and `Load.repo/1` return ExUnit and repo options with the
  waits scaled: the ExUnit `timeout` and `assert_receive_timeout`, and the
  repo `timeout`, `connect_timeout`, `queue_target`, `queue_interval` and
  `ownership_timeout`. Every other option, `refute_receive_timeout` and the
  pool size among them, is kept. A performance budget a requirement states
  is not a wait and is never scaled.
- `LagrangeTestKit.start/1` passes its ExUnit options through `Load.exunit/1`
  and prints `test waits xF (load L on N CPUs)` when the factor is over 1.
- The kit's own default waits follow the factor: `Within.until/2` (1 s),
  `Owner.allow/3` (15 s) and the watchdog ceiling (900 s, 1 800 s), so the
  ceiling stays above the scaled test timeout. A wait a caller gives is kept.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `test-kit`: adds `testing/FR-1484` (the factor), `testing/FR-1485` (the
  scaled ExUnit and repo options) and `testing/FR-1486` (the kit's default
  waits).

## Impact

- `packages/lagrange_test_kit`: `lib/lagrange_test_kit/load.ex` (new),
  `lagrange_test_kit.ex`, `within.ex`, `owner.ex`, `watchdog.ex`, two test
  files, the surface rows, README and CHANGELOG.
- Products: RESHER adopts it in its own change (`test/test_helper.exs` and the
  test repo config); a product that does not call `Load.exunit/1` or
  `Load.repo/1` sees only the kit's default waits scale.
- An idle host (factor 1) runs exactly as today.

## Consumers

- RESHER: `test/test_helper.exs` passes its ExUnit options through
  `LagrangeTestKit.Load.exunit/1`, and the test block of `config/runtime.exs`
  passes the repo waits through `LagrangeTestKit.Load.repo/1` (RESHER draft
  `218-scale-test-waits-by-host-load`). Its staging prepush on the loaded
  loop host stops failing on ExUnit and `DBConnection` timeouts.
  Cost: a pin raise and two call sites.
  Escape hatch: a product that keeps calling `ExUnit.start/1` with its own
  numbers keeps them unscaled; a wait passed explicitly to `Within.until/2`
  or `Owner.allow/3` is kept as written.
- Axonn and Reelsberry: any suite started with `LagrangeTestKit.start/1`
  scales its ExUnit waits with no call change on a pin raise, and an idle
  host keeps every wait as written (factor 1).
  Cost: none on an idle host; on a loaded host a real hang is reported up to
  8 times later.
  Escape hatch: pass `exunit: [timeout: ...]` to `start/1` and the given
  number is scaled; a product that must not scale calls `ExUnit.start/1`
  itself.
