## Why

Two approved changes move a kit from a package's `test/support` into its `test_kit/`, where a product's test build reaches it: `give-the-test-kits-engine-and-hosting-builders` task 4.1 (`Lagrange.Resource.Test.Isolation`) and `ship-conformance-kits-with-dsl-packages` task 1.1 (`Lagrange.Resource.Test.Transitions`). The test-integrity guard refuses both moves for an agent, so neither task can be finished by a lane or the loop:

- The guard's test files are the `tests:` globs of `source_rules:` (`lagrange@61469e52a:packages/gatehouse/lib/gatehouse/source_rules/test_integrity.ex:104`), which here are `packages/*/test/**/*.{ex,exs}` (`./.gatehouse.exs:274`). A `test/support` file counts; its new home under `test_kit/` does not.
- A moved assertion line counts as moved only when another test file adds it (`lagrange@61469e52a:packages/gatehouse/lib/gatehouse/source_rules/test_integrity.ex:189`). Moving each kit therefore reads as `1 assertion lines removed and 0 added against the base` (design, Evidence), and the guard blocks the commit (`lagrange@61469e52a:packages/gatehouse/lib/gatehouse/source_rules/test_integrity.ex:153`).
- The loop met it first: commit 72b68f5ae, task 4.1, "the move to test_kit/ is left out because test_integrity refuses it".

Adding `test_kit/` to the shared `tests:` globs is no fix: every hygiene rule reads those globs, and a kit legitimately does what the rules forbid in a test (`./.gatehouse.exs:270` already excludes kits from the source rules).

## What Changes

- `integrity: [kits: globs]` names test kit files. An assertion line a test file loses and a kit file of the diff adds, whitespace aside, is moved, as between two test files. A kit file is never judged itself: it is code, not a test (`verification/FR-1401`).
- `.gatehouse.exs` names `packages/*/test_kit/**/*.ex` as the kits.

## Non-Goals

- Judging a kit's own assertion lines. A kit is code under its package's tests.
- The `tests:` globs and every other source rule.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-1401` added.

## Impact

- `gatehouse`: `Gatehouse.SourceRules.TestIntegrity` (private functions only) and a new test `packages/gatehouse/test/gatehouse/source_rules/test_integrity_kits_test.exs`.
- `.gatehouse.exs`: one `integrity:` key under `source_rules:`.
