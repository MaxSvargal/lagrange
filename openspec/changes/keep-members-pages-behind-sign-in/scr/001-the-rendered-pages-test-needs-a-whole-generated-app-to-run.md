# SCR-001: `platform/FR-241/S1` asks the rendered pages test to run, which needs a whole generated application

Recommended: accept the proposed text: S1 is decided over the rendered router and the rendered `@paths`, and the real run joins the generated-application check of `platform/FR-233`.

Status: accepted

Accepted 2026-11-24 by person (owner: apply all proposals)

## Trigger

Signature: verify-exit-3
Criterion: `platform/FR-241/S1`
Iterations affected: 1 (task 2.1)
Cost to date on this criterion: $0.00

## Current text

> - **WHEN** the application's generated pages test runs
> - **THEN** it expects `/about` at `/about` and `/` at `/sign-in`, and passes

Task 2.1's oracle adds: "the rendered test exits 0".

## Why the loop cannot satisfy it

The plan of `platform/FR-240/S1` brings accounts, so the generated
application needs AshPostgres, a migrated database, AshAuthentication and
the vendored `lagrange_test_kit` before its `test/pages_test.exs` can run.
No test in `lagrange_gen` generates, fetches and runs such an application
today; the runner that does is the one `platform/FR-233` asks for
(`compile-every-generated-app-without-warnings`), and none of its tasks
are done.

What task 2.1 does instead, in
`packages/lagrange_gen/test/lagrange_gen/members_pages_test.exs`: it reads
the rendered `@paths` from the rendered `test/pages_test.exs`, checks that
the test iterates `{path, expected}` and asserts `assert_path(expected)`,
and follows each path through the rendered router and the rendered
`Members` plug, redirects included, as the rendered test's `visit/2`
does. Every page lands where the rendered test expects. What is not run
is the rendered file itself under ExUnit in a generated application.

## Fault layer

Task

The requirement holds and the code meets it as far as the rendered router
can show. The task asks for a run that depends on infrastructure another
approved change builds. This is filed so the gap is visible rather than
ticked over.

## Proposed replacement

> - **WHEN** the rendered pages test's `@paths` are followed through the
>   rendered router as a signed-out visitor
> - **THEN** it expects `/about` at `/about` and `/` at `/sign-in`, and each
>   path lands where it expects

And in `compile-every-generated-app-without-warnings`, once its runner
exists: run the generated `test/pages_test.exs` of the accounts fixture
plan with a members' page, and require exit 0.

## Behavior change?

**NO**

The generated code is the same under both texts. Only where the proof
runs changes: the rendered router now, the generated application later.

## Blast radius

contained
Capabilities affected: platform

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/platform/spec.md (the scenario above)
- [ ] tasks.md (regenerate, do not hand-patch)
- [ ] tests for `platform/FR-241/S1`, which pass under both texts

## Alternatives considered

- Generate the application in the test, fetch its dependencies and run
  `mix test` against a test database. Rejected for this change: it builds
  the generated-application runner `platform/FR-233` already owns, in a
  second place, and puts a database and a dependency fetch in a unit
  suite.
- Tick 2.1 on the emulation alone. Rejected: the oracle says the rendered
  test exits 0, and nothing ran it.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: accept as recommended; compile-every-generated-app-without-warnings is still 0 of 4, so FR-241/S1 is decided over the rendered router and @paths, task 2.1 and D3 say so, and the run of the rendered test moves to that change as its scr/001-run-the-generated-pages-test-of-a-members-page.md.
