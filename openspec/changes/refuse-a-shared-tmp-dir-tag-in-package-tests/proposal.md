## Why

`package_repeat` runs seeds of one suite side by side. A test tagged plain
`:tmp_dir` gets `tmp/<module>/<test>` under the working directory, and
ExUnit removes that folder before the test, so two seeds share and delete one
folder. MEASURED 2026-11-14: two concurrent
`mix test test/gatehouse/budget_test.exs:178` with `--seed 1` and `--seed 2`
failed one of the two in 0.2 s (`BudgetTest` "two runners of 3 lanes on 4
slots", the runner's working directory was gone). With
`tmp_dir: Gatehouse.Tests.TmpDir.run()` both pass (commit `1b42e5473` fixes that
test and four `lagrange_loop` files). 147 plain `@tag`, `@moduletag` and
`@describetag :tmp_dir` lines remain in `packages/*/test`, and every new test
copies the form it sees first.

## What Changes

- **A source rule refuses a plain `:tmp_dir` tag** (`testing/FR-1279`) in
  package tests, naming the file, the line and the replacement
  `tmp_dir: Gatehouse.Tests.TmpDir.run()`.
- **A ratchet holds the count** (`testing/FR-1280`). The rule reports only
  lines above a ceiling recorded at 147; the ceiling can only fall, and the
  migration of the 147 lines is a mechanical edit done in tasks.

## Non-Goals

- Tests that make their own folders under `System.tmp_dir!/0`.
- Changing `Gatehouse.Tests.TmpDir`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1279` and `testing/FR-1280`.

## Consumers

- Lagrange: `packages/gatehouse/lib/gatehouse/source_rules/test_hygiene.ex`.
- Axonn, Reelsberry, RESHER: no edit; the rule reads their package tests when
  they run Lagrange's gate, with their own ceiling at their count.

Cost: a test author writes a longer tag; `mix fix` rewrites it.
Escape hatch: none; a test that needs a shared folder uses `System.tmp_dir!/0`.

## Impact

`packages/gatehouse` (`Gatehouse.SourceRules.TestHygiene`), the ratchet file
row in `.gatehouse.exs`, and 147 tag lines across packages.

## Metric

Plain `:tmp_dir` tag lines: 147 on 2026-11-14, target 0 after the migration task.
