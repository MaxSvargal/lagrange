## Why

A test that ExUnit stops at its 60 000 ms default fails a run that would have passed. On a machine shared with other lanes the node's one file server queues calls, and a test that takes seconds alone waits past the minute inside `:file.call/2`: on 2026-11-27, four package suites run side by side at load 36 to 47 timed out tests in `gatehouse_openspec` (`gatehouse_metrics_test.exs:86`, `renumber_test.exs:147` and `:157`), `gatehouse` and `lagrange_loop`, and each passed when its suite ran alone. `docs/agents/testing-runs.md` ("What bounds a hung test") keeps the default on purpose, and `LagrangeTestKit.Watchdog` already bounds a run that stops making progress at 900 000 ms.

The owner decided on 2026-11-28 that tests get more time, so that under load they have a chance to pass.

## What Changes

- `LagrangeTestKit.start/1` starts ExUnit with `timeout: 180_000` and `assert_receive_timeout: 3_000`; a suite's `exunit:` option still overrides either.
- The suites that start ExUnit themselves and run long take the same `timeout:`: `packages/gatehouse`, `packages/gatehouse_openspec`, `ops` and `packages/lagrange_host` (whose `:local_play` five minutes stay).
- `docs/agents/testing-runs.md` names the new ceiling and the owner's decision.

## Non-Goals

- Scaling the ceiling by load. A fixed ceiling three times the old one covers the measured case; the watchdog bounds a hang either way.
- The small suites that call `ExUnit.start/1` directly and finish in seconds (`lagrange_ai`, `lagrange_browser`, `lagrange_canvas`, `lagrange_payments`, `lagrange_site`, `live_optimistic`).
- `refute_receive_timeout`: a longer one slows every passing test that uses it.

## Impact

- `packages/lagrange_test_kit/lib/lagrange_test_kit.ex` (`start_exunit/2`) and a test of it.
- `packages/gatehouse/test/test_helper.exs`, `packages/gatehouse_openspec/test/test_helper.exs`, `ops/test/test_helper.exs`, `packages/lagrange_host/test/test_helper.exs`.
- `docs/agents/testing-runs.md`.

## Consumers

- RESHER: its test helper calls `LagrangeTestKit.start_platform/1`, so its tests get three minutes and three seconds per `assert_receive`.
  Cost: a test that hangs is reported after three minutes, not one.
  Escape hatch: `exunit: [timeout: 60_000]` in its helper.
- Axonn: as RESHER.
  Cost: as RESHER.
  Escape hatch: as RESHER.
