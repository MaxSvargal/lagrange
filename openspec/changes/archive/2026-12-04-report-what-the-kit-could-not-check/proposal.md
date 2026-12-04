## Why

A review of the test kit on 2026-12-01 found that a derived suite stays
green while it checks nothing for an action:

- The kit's coverage formatter
  (`packages/lagrange_resource/test_kit/lagrange/test_kit/examples/formatter.ex:2`)
  is never registered: `start_exunit`
  (`packages/lagrange_test_kit/lib/lagrange_test_kit.ex:439`) sets only
  `ExUnit.CLIFormatter` and the watchdog. Actions the kit cannot build,
  actions it skips and uncovered outcomes are printed nowhere.
- `written?`
  (`packages/lagrange_resource/test_kit/lagrange/test_kit/examples/domain.ex:184`)
  drops an action from the suite as soon as it declares `outcomes`, with
  or without a companion test that covers them.
- Mounted suites pass no `lock:`, and a missing lock reads as `[]`.

So a new resource with an action the generator cannot build, or with
`outcomes` and no companion, adds no example and no line. It depends on
`record-the-mounted-suites-tests`, which makes the mounted suites real
test files whose results this report reads.

## What Changes

- **The report is always on.** The mount registers the kit's formatter;
  every run prints, per domain, the actions it could not build, the
  actions skipped with their reasons, and the outcomes no example covers.
- **Unchecked is red unless recorded.** An action the kit cannot build,
  or an outcome no example or companion covers, fails the run unless a
  skip with a reason names it. A skip is a counted escape, as in
  `unify-the-checks-under-one-key`.
- **`outcomes` does not hide an action.** An action stays in the derived
  suite until a companion test covers each of its outcomes.
- **A mounted suite without a lock file fails** instead of reading `[]`.

## Consumers

- Lagrange: `packages/lagrange_test_kit/lib/lagrange_test_kit.ex`,
  `packages/lagrange_resource/test_kit/lagrange/test_kit/examples/domain.ex`;
  each package's mounted run.
- RESHER through its pin: the same mount under the product preset.

Cost: a first run lists every action nobody checks; each becomes an
example, a companion or a skip with a reason.
Escape hatch: a skip with a reason, counted and only going down.

## Impact

What counts as a red run of the derived suites changes for every package
and product, so the person approves it.
