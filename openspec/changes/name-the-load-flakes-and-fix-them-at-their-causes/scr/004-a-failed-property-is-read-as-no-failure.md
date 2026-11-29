# SCR-004: a failed property is read as no failure

Status: accepted

Accepted 2026-11-24 by person (owner: apply all proposals)

## Trigger

Signature: repeat-gap
Criterion: tasks.md section 3 (gatehouse flakes), task 3.6
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

> Section 3 of `tasks.md` names how a seeded repeat and `mix
> gatehouse.flake` report a failed test. No task names a failed property
> or a failed doctest.

## Why the loop cannot satisfy it

The 3.6 pair, two `mix gatehouse.flake packages/gatehouse_openspec/test`
runs side by side on 2026-11-06, failed once on each side, both at run
12, in the property "every added id appears in exactly one row's added
column" of `archive_index_test.exs`. Each run was reported only as
`failed: exit status 2; the output ended:` and a stack trace, without the
error, so the cause could not be named.

`Gatehouse.Tests.SuiteChecks.failures/1` splits ExUnit's output on
`N) test ` headings only. ExUnit heads a failed property `N) property `
and a failed doctest `N) doctest `, so each is dropped:

- `mix gatehouse.flake` falls back to the output's last lines, which hold
  the stack trace and not the error.
- `SuiteChecks.seeded_runs/3` reads a seed with only a failed property as
  `{:ok, []}`, so `package_repeat` passes a property that fails under one
  seed. That is a missed catch, not only a poor report.

No task of this change covers it.

What this lane did, test first:

- Red on the base: the new test in `suite_checks_test.exs` read one
  failure, the test, out of an output with a failed property, a failed
  doctest and a failed test.
- Fix: `failures/1` splits on and reads `test`, `property` and `doctest`
  headings.
- Verify: the 14 tests of `suite_checks_test.exs` and the 3 of
  `gatehouse_flake_test.exs` pass.
- Fault-injection: packages/gatehouse/lib/gatehouse/tests/suite_checks.ex --
  failures/1 read `test` headings only, as before
- Caught-by: packages/gatehouse/test/gatehouse/tests/suite_checks_test.exs:215
  -- "a failed property and a failed doctest are read as failures, as a
  failed test is"

## Fault layer

Plan

The change's task list lacks this defect. The code fix itself is Code
layer and is done.

## Proposed replacement

> - [ ] 3.13 Read a failed property and a failed doctest as failures. Write the test first in `packages/gatehouse/test/gatehouse/tests/suite_checks_test.exs` under the subject `Gatehouse.Tests.SuiteChecks.failures/1`: ExUnit output with a failed property, a failed doctest and a failed test gives three failures, each named with its kind and module, and the property's detail holds its error. Red on the base: one failure. Then split and read on all three headings. Oracle: restoring the `test`-only heading fails this test.

## Behavior change?

**YES**

A seed whose only failure is a property or a doctest now fails
`package_repeat`, and `mix gatehouse.flake` names the property and its
error where it printed the output's tail.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/testing/spec.md
- [x] tasks.md (add 3.13 as above)
- [x] tests for task 3.13, in `suite_checks_test.exs`

## Alternatives considered

- Widen the flake tool's tail so the error shows: rejected, because the
  seeded repeat would still pass a failed property.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: accept as recommended; no task names a failed property or doctest, and the fix is on main (SuiteChecks.failures/1 reads test, property and doctest headings, its test at suite_checks_test.exs:215), so task 3.13 records it with its evidence and stays open for a rerun on the current base.
