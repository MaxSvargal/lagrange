# SCR-004: a dependency advisory is a standing report

Status: accepted

Recommended: accept; `testing/FR-297` says an advisory never blocks a release, and FR-1176 failed every push gate that met one.

<!-- Written by the orchestrator on 2026-12-04. -->

## Trigger

Signature: contradiction
Criterion: `verification/FR-1176` against `testing/FR-297`
Iterations affected: task 2.1
Cost to date on this criterion: $0.00

## Current text

> In `precommit` a warned step SHALL stay `warned`, and so SHALL a step
> keyed on the actor (`testing/FR-1343`) in every gate, whose warning is
> a non-agent's report.

## Why the loop cannot satisfy it

`deps.audit` returns `warned` for every advisory outside `deps.accepted`
(`ash` 3.39.0, `ash_authentication` 4.15.1, `ash_sql` 0.8.7,
`yaml_elixir` 2.12.2 on 2026-12-04). It declares no `warns:`, so every
`prepush` since FR-1176 ended it `failed`. No change and date own an
advisory: a new one appears whenever a writer publishes it.

## Fault layer

Spec

## Proposed replacement

> In `precommit` a warned step SHALL stay `warned`, and so SHALL a step
> keyed on the actor (`testing/FR-1343`) in every gate, whose warning is
> a non-agent's report, and a step declaring `warns: :report`, whose
> requirement makes its warning a standing report (`deps.audit`,
> `testing/FR-297`).

S6 gains the `warns: :report` fixture and the `deps.audit` declaration.

## Behavior change?

**YES**

`prepush` and `openspec.check` keep `deps.audit`'s warning instead of
failing it. A `failed` audit (an unreadable lock) still fails.

## Blast radius

contained
Capabilities affected: verification

## Downstream regeneration required

- [x] specs/verification/spec.md: the `verification/FR-1176` sentence and `S6`
- [x] design.md: D6
- [x] tasks.md: task 2.1's note
- [x] tests: `verification/FR-1176/S6` in `packages/gatehouse/test/gatehouse/step_warns_test.exs`
- [x] code: `Gatehouse.Warns.judge/2`, `Gatehouse.Step`, `Gatehouse.Steps.step(:"deps.audit")`, `Ops.Gates.steps/1` keeps a step's own `warns:`

## Alternatives considered

- A dated `warns:` row for `deps.audit` in `Ops.Gates`. Rejected: it
  fails again on its date, and FR-297 says never.
- Mark `deps.audit` `actor: true`. Rejected: its verdict does not
  depend on the actor.

## Decision

By: orchestrator (standing permissions items 12 and 13)
Date: 2026-12-04
Rationale: an advisory is updated when convenient and never holds a release (`testing/FR-297`).
