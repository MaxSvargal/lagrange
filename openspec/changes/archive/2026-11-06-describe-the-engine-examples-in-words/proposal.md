## Why

A trial archive of the ready changes on 2026-11-06 left `mix openspec.check`
reporting two backticked names in `openspec/specs/engine/spec.md` that name
nothing: `Shop.MonthClose` (`engine/FR-557/S1`) and `Shop.ReferenceCapture`
(`engine/FR-562/S1`). Both come from `split-the-flow-runtime-from-agent-
words`. They are example fixtures, and the spec-reference check
(`verification/FR-073`, a living spec names only what exists) reads a
backticked module name as a claim that the module exists. The first answer
was to baseline both names in `ops/baselines/spec_refs.baseline`; it
was set aside, because a baseline row hides the wording instead of
fixing it, and the framework names no product.

## What Changes

- **`engine/FR-557` and `engine/FR-562` describe their examples in words.**
  The scenarios keep every `GIVEN`, `WHEN` and `THEN` meaning and name the
  example flow by what it does ("a month-close flow", "a flow whose name
  ends in ReferenceCapture") instead of by a backticked module the
  framework does not ship.
- **No requirement sentence changes.** Only the `GIVEN` and `WHEN` lines of
  `engine/FR-557/S1` and `engine/FR-562/S1` are reworded, and the title of
  neither requirement moves.

## Non-Goals

- Editing a test. The fixtures keep their `Shop.*` module names; the
  spec-reference check reads `openspec/specs/**` and nothing under `test/`.
- A baseline row for either name.
- Reviewing the other illustrative names in the spec baseline
  (`Shop.Basket`, `Shop.Orders`, `Pkg.*`). Each is an older row; replacing
  them is a change of its own once this one shows the wording holds.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `engine`: `engine/FR-557` and `engine/FR-562`, the wording of two
  scenarios.

## Impact

- `openspec/specs/engine/spec.md`, at archive.
- No code, no test, no baseline. The five scenarios stay graded by the
  `lagrange_engine` tests that grade them today, `run_subject_test.exs`
  and `process_defaults_test.exs`.
- The `engine/FR-562` body is the living text as SCR-001 of
  `keep-the-package-suites-honest` narrowed it, word for word, so the
  archive does not undo that decision.
