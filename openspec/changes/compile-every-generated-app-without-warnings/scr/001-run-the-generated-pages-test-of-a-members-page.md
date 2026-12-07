# SCR-001: the generated-application check runs no generated test, so `platform/FR-241`'s pages test is never run

Status: accepted

Recommended: accept; once the runner of `platform/FR-233` exists, it also runs the generated `test/pages_test.exs` of the accounts fixture plan with a members' page, and requires exit 0.

<!-- Written by the person deciding SCR-001 of keep-members-pages-behind-sign-in, which asks for this edit in this change's files. -->

## Trigger

Signature: verify-exit-3
Criterion: `platform/FR-241/S1` (in keep-members-pages-behind-sign-in), `platform/FR-233`
Iterations affected: 1 (task 2.1 of keep-members-pages-behind-sign-in)
Cost to date on this criterion: $0.00

## Current text

`platform/FR-233` compiles each fixture plan's generated application
without warnings. It runs none of the generated application's tests.

## Why the loop cannot satisfy it

`keep-members-pages-behind-sign-in` now decides `platform/FR-241/S1`
over the rendered router and the rendered `@paths`, because the
generated `test/pages_test.exs` needs AshPostgres, a migrated database,
AshAuthentication and the vendored `lagrange_test_kit` to run, and only
this change's runner generates and builds such an application. Without
this edit nothing ever runs the rendered pages test under ExUnit.

## Fault layer

Task

## Proposed replacement

Task 1.2 (or a task after it) gains: with the five fixture plans, add the
accounts plan of `platform/FR-240/S1`, whose members' page is `/`, and
run its generated `test/pages_test.exs` in the generated application
against the test database; verify it exits 0, expecting `/about` at
`/about` and `/` at `/sign-in`. Oracle: a generated `@paths` whose `/`
expects `/` fails that run.

## Behavior change?

**NO**

The generated code is the same; only the proof runs in a whole
generated application.

## Blast radius

contained
Capabilities affected: platform

## Downstream regeneration required

- [ ] tasks.md (the task above)
- [ ] none of specs/, contract.yaml

## Alternatives considered

- Run the rendered test inside `lagrange_gen`'s unit suite. Rejected in
  SCR-001 of keep-members-pages-behind-sign-in: it builds this change's
  runner a second time and puts a database and a dependency fetch in a
  unit suite.

## Decision

By: orchestrator (on the owner's behalf, standing grant 13)
Date: 2026-12-03
Rationale: Decided by the orchestrator on the owner's behalf under standing grant 13, 2026-12-03: accepted as recommended; task 1.4 runs the generated `test/pages_test.exs` of the accounts plan with a members' page and requires exit 0. Reason: otherwise nothing ever runs the rendered pages test of `platform/FR-241`, so a page left open to signed-out visitors goes unseen.
