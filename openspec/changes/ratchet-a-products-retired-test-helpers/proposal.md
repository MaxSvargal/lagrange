## Why

A product moving its tests onto `lagrange_test_kit` retires its own test
helpers one by one, but nothing stops a new test from calling a retired
helper again. RESHER change `219-hold-new-tests-on-the-platform-kit` (approved)
asks the platform for this check as its request P1 and stands its group 1
on it (`resher@0586cedac9bc:openspec/changes/219-hold-new-tests-on-the-platform-kit/proposal.md:19`,
task 1.0 at `resher@0586cedac9bc:openspec/changes/219-hold-new-tests-on-the-platform-kit/tasks.md:7`).
Its design lists 21 helpers to hold: `with_app_env` per configuration key
(`resher@0586cedac9bc:test/support/env.ex:17`), port setters, the
`tenant_isolation_test` macro (`resher@0586cedac9bc:test/support/tenant_isolation.ex:52`),
`ResherWeb.ConnCase.sign_in/2` (`resher@0586cedac9bc:test/support/conn_case.ex:53`)
and local `defp` refusal helpers
(`resher@0586cedac9bc:openspec/changes/219-hold-new-tests-on-the-platform-kit/design.md:111-131`).

What the platform has today does not do it:

- `Gatehouse.Tests.SuiteChecks` runs `[:overlap, :sync, :private, :stale]`
  (`packages/gatehouse/lib/gatehouse/tests/suite_checks.ex:13`); its
  ceiling rows are package-wide counts (`lines`, `sync`) judged by
  `over/2` (`packages/gatehouse/lib/gatehouse/tests/suite_checks.ex:210`),
  none counts calls of a named helper.
- `Gatehouse.DocRules.forbidden/1`
  (`packages/gatehouse/lib/gatehouse/doc_rules.ex:214`) forbids a pattern
  outright in documents; switched on today it would fail every existing
  call, so it cannot hold a debt that only falls.
- Bookkeeping keys and ratchets rows (`packages/gatehouse/lib/gatehouse/bookkeeping.ex:15-22`)
  but measures nothing itself.
- A tree-wide count alone lets a commit remove a call in one file and add
  one in another; RESHER's design needs the refusal per changed file.

The consumer is RESHER (219, group 1, and the helpers that
`207-move-tests-onto-lagrange-test-kit` and `190-derive-tests-from-declarations`
retire). Any product moving onto the kit can list its own helpers the same
way.

## What Changes

- **Retired helpers are counted and held** (`testing/FR-1838`): a
  `SuiteChecks` check `:retired` reads `tests: [retired_helpers: [...]]`
  from `.gatehouse.exs`, each entry a row key, a matcher (a call by
  function name, optionally its module and first literal argument; a local
  `defp` name; a `use` of a module; or a regex) and the replacement to name.
  It counts each helper's calls in the test files outside `test/support`
  and compares them with the row of `retired_helpers.ceiling` beside
  `test.ceiling`. A row commented out (`# waits: <reason>`) is not checked.
- **A changed file may not add a call**: a test file the diff adds or
  changes that holds more calls of an active row's helper than the same
  file on the base is a finding naming the helper, the file, the line and
  the replacement, even when the tree's count did not grow.
- **Rows only fall**: a count above its row is a finding; a row above the
  base's row without a `# change: <id>` suffix is a finding; a row above
  the count is reported with the lower value to write.
- The product preset's precommit runs the check as step `retired_helpers`
  (`packages/gatehouse/lib/gatehouse/preset.ex:5-23`); with no
  `retired_helpers:` entries it finds nothing.

## Non-Goals

- Writing RESHER's list or rows: RESHER 219 tasks 1.1 to 1.3 and its
  person files do that.
- Counting through `import` resolution: a call matches by its name and,
  when given, the alias it is written with.
- A `--write` command: the finding prints the row to write.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1838`, the retired-helper ratchet.

## Impact

- `packages/gatehouse/lib/gatehouse/tests/suite_checks.ex` (`:retired`),
  a new `packages/gatehouse/lib/gatehouse/tests/retired_helpers.ex`,
  `packages/gatehouse/lib/gatehouse/tests/settings.ex` (`retired_helpers:`),
  `packages/gatehouse/lib/gatehouse/preset.ex` (step), and the step's
  entry in the gate table.
- Lagrange's own packages: `SuiteChecks.report/2` runs every check, so the
  new check runs there too and finds nothing without entries.
