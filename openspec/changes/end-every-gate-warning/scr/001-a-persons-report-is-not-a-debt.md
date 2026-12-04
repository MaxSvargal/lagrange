# SCR-001: a warning of a step keyed on the actor is not ended

Status: accepted

Recommended: accept; a step keyed on the actor warns only for a non-agent's finding, which `testing/FR-1343` makes a report by design, so ending it fails every push that carries a person's approved edit.

<!-- Written by the orchestrator integrating Lagrange on 2026-12-03. -->

## Trigger

Signature: contradiction
Criterion: `verification/FR-1176` against `testing/FR-1343`
Iterations affected: task 2.1
Cost to date on this criterion: $0.00

## Current text

> In `prepush` and `openspec.check`, a warned step SHALL end `failed`
> when it declares no `warns:`, when its date has passed, or when its
> change is neither open nor archived

## Why the loop cannot satisfy it

`readonly` and the other steps with `actor: true` return `warned` for a
finding by a person or the runner and `failed` for the same finding by
an agent (`Gatehouse.Actor.outcome/3`). The integration prepush of
2026-12-03 over base `main` carries person-approved `contract.yaml`
edits, so `readonly` warned for the person and FR-1176 failed it for
having no `warns:`. No change and date can own that warning: it is the
gate telling a person what they touched, and it recurs on every push
that lands a person's approval.

## Fault layer

Spec

## Proposed replacement

> In `prepush` and `openspec.check`, a warned step SHALL end `failed`
> when it declares no `warns:`, when its date has passed, or when its
> change is neither open nor archived, unless the step is keyed on the
> actor (`testing/FR-1343`): its warning is a non-agent's report and
> SHALL stay `warned` in every gate

> #### Scenario: a step keyed on the actor {#verification/FR-1176/S6}
> - **GIVEN** a fixture step with `actor: true` that returns `{:warned, "x"}` with no `warns:`, and the date 2026-12-02
> - **WHEN** a `prepush` or `openspec.check` run of the fixture runs it
> - **THEN** the step ends `warned` and the run passes, and the same step without `actor: true` ends `failed`

## Behavior change?

**YES**

A `prepush` or `openspec.check` run keeps an actor-keyed step's warning
instead of failing it. An agent's run of the same step still fails, by
`testing/FR-1343`.

## Blast radius

contained
Capabilities affected: verification

## Downstream regeneration required

- [x] specs/verification/spec.md: the `verification/FR-1176` sentence and `S6`
- [x] tasks.md: task 2.1's note
- [x] tests: `verification/FR-1176/S6` in `packages/gatehouse/test/gatehouse/step_warns_test.exs`
- [x] code: `Gatehouse.Warns.judge/2`

## Alternatives considered

- Give `readonly` a `warns:` row. Rejected: the row would need a change
  and a date for a warning that never ends.
- Run the integration prepush with the base at its head. Rejected: an
  empty diff makes every step judge the whole tree.

## Decision

By: orchestrator (standing permissions items 12 and 13)
Date: 2026-12-03
Rationale: an actor-keyed warning is a person's report, never an agent's debt; an agent's finding still fails.
