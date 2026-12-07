## Why

The sign-in throttle (`accounts/FR-049`) counts attempts in fixed
windows aligned to the wall clock, read from `System.system_time/1` in
`over/3` and from Hammer's own `ETS.now/0` in every hit. No test can
hold that clock still. A test that fills an hour window and asserts the
wait is over 60 seconds fails whenever it runs in the last minute of a
wall-clock hour, and a test whose hits straddle a window's end sees the
count split across two windows.

Axonn's `steady-the-load-flakes-seen-on-1201` task 1.1 is that flake:
`axonn@f3157eb6e:apps/axonn_web/test/axonn_web/auth/throttle_test.exs:33` asserts
`seconds > 60` after five reset requests and fails on the loop host.
The cause is in Lagrange, and the fix is a clock the test can freeze.

## What Changes

- **Windows by the platform clock (`accounts/FR-095`).** The throttle
  counts by `Lagrange.Engine.Clock`, the clock every engine module
  reads and the test kit freezes with `LagrangeTestKit.Clock.freeze/1`
  and `advance/1`. With no clock bound or frozen it is the system clock,
  so production behaviour does not change.
- **Same counter, other time source.** `Throttle.Counter` stays a
  Hammer ETS counter, under the same name and supervision; it takes a
  fixed-window algorithm module that reads the platform clock in place
  of Hammer's `ETS.now/0`.

## Non-Goals

- Changing any limit or window of `accounts/FR-049`.
- `LagrangeWeb.RateLimit` and other counters.
- Axonn's test: it freezes the clock once this lands.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `accounts`: `accounts/FR-095`.

## Consumers

- Axonn: `openspec/changes/steady-the-load-flakes-seen-on-1201/tasks.md` task 1.1 freezes the
  clock in its throttle test.
- Reelsberry: none today.

Cost: one algorithm module.
Escape hatch: the system clock when nothing is bound.

## Impact

- `packages/lagrange_web_kit/lib/lagrange_web/auth/throttle.ex`, a
  new `packages/lagrange_web_kit/lib/lagrange_web/auth/throttle/clock_window.ex`.

## Evidence

Read on Lagrange 46282fbd4c, Hammer 7.5.0 and Axonn `deploy-axonn-with-the-framework-scripts`, 2026-12-03.

| What | Where |
|---|---|
| The wait from the system clock | `packages/lagrange_web_kit/lib/lagrange_web/auth/throttle.ex:220` |
| The counter | `packages/lagrange_web_kit/lib/lagrange_web/auth/throttle.ex:26` to `:30`, started at `packages/lagrange_web_kit/lib/lagrange_web/extension.ex:18` |
| Hammer reads its own clock, takes an algorithm module | `hammer@7f9621ebb137f94d:lib/hammer/ets/fix_window.ex:100`, `hammer@7f9621ebb137f94d:lib/hammer/ets.ex:55` (hex 7.5.0, cited by its mix.lock checksum) |
| The platform clock and its freeze | `packages/lagrange_engine/lib/lagrange/engine/clock.ex:18`, `packages/lagrange_test_kit/lib/lagrange_test_kit/clock.ex:13` |
| `lagrange_web_kit` already depends on the engine | `packages/lagrange_web_kit/mix.exs:67` |
| The limits | `openspec/specs/accounts/spec.md:1336` (`accounts/FR-049`) |
| The Axonn flake | `axonn@f3157eb6e:openspec/changes/steady-the-load-flakes-seen-on-1201/tasks.md:5`, `axonn@f3157eb6e:apps/axonn_web/test/axonn_web/auth/throttle_test.exs:33` |
