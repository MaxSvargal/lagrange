# SCR-002: `packages compile alone` does not compile `lagrange_loop`

Status: accepted

Recommended: accept option A; scenario S1 of `testing/FR-1289` names a package the step compiles.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: spec-code-mismatch
Criterion: `testing/FR-1289/S1`
Iterations affected: 1 (task 2.1, lane `lane/speed-step-keys`, 2026-11-18)
Cost to date on this criterion: $0.00

## Current text

> **GIVEN** a pass store holding a pass for every package and the starter,
> and a lane that edits one file in `packages/lagrange_loop/lib`
> **WHEN** `packages compile alone` runs
> **THEN** `lagrange_loop` and each package that compiles against it run,
> every other package is printed passed on its hash, and the starter runs

## Why the loop cannot satisfy it

`Ops.Gates.Runs.packages_compile_alone/0` compiles six kernel packages:
`lagrange_engine`, `lagrange_kernel`, `lagrange_billing`,
`lagrange_storage`, `lagrange_model_access` and `lagrange_resource`. The
starter (`Ops.Starter`, `platform/FR-065`) is built from seven:
those six and `lagrange_test_kit`, with its template in
`packages/lagrange_kernel/priv/templates/starter`. `lagrange_loop` is in
neither list, and none of them depends on it by path. An edit in
`packages/lagrange_loop/lib` therefore changes no input of the step, so
under `testing/FR-1289` no package compiles and the starter does not run,
which is what S2 asks for a test-only edit. S1 can only hold if the step
also compiled `lagrange_loop`, which `testing/FR-1289` does not ask and
which would add a compile to every prepush.

## Fault layer

Spec

## Proposed replacement

Option A (recommended), S1 names a kernel package:

> **GIVEN** a pass store holding a pass for every package and the starter,
> and a lane that edits one file in `packages/lagrange_resource/lib`
> **WHEN** `packages compile alone` runs
> **THEN** `lagrange_resource` and each package of the step that compiles
> against it run, every other package is printed passed on its hash, and
> the starter runs

Option B: keep S1 and add `lagrange_loop` to the packages the step
compiles alone. Rejected as the default: it widens what the step checks,
a non-goal of this change, and costs a compile on every run.

## Behavior change?

**NO** (option A): the requirement body is unchanged; only the example
package of S1 moves to one the step compiles.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [x] specs/testing/spec.md (`testing/FR-1289/S1`)
- [x] tasks.md (task 2.1 names the package of S1)
- [x] tests for `testing/FR-1289/S1`

## Alternatives considered

- Option B above.
- Drop "and the starter runs" from S1. Rejected: a kernel package edit
  must rerun the starter, and S1 is the scenario that shows it.

## Decision

By: orchestrator (standing permission 13, on the owner's behalf)
Date: 2026-11-19
Rationale: option A, as recommended; logged in the orchestrator's decisions.tsv.
