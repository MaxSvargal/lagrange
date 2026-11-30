# SCR-001: `verification/FR-1241` puts kit sources under a mutation ceiling step that is withdrawn

Recommended: accept the proposed text: kit sources join the default mutation focus and their survivors reach the weekly inbox, with no gate step; behaviour YES.

Status: accepted
Covers: openspec/changes/derive-verification-from-declarations/specs/verification/spec.md#verification/FR-1241
Covers: openspec/changes/derive-verification-from-declarations/tasks.md#3.2

## Trigger

Signature: contradiction
Criterion: `verification/FR-1241/S1`
Iterations affected: 0 (found while drafting `run-mutation-testing-on-demand-and-weekly`, before task 3.2 ran)
Cost to date on this criterion: $0.00

## Current text

> The mutation ceiling step SHALL include every `test_kit/` source of a
> package with a kit as one partition per package, so a survivor in a kit's
> code counts against that package's row. Fault injection into a kit
> SHALL run against the kit's own suite, not a product's.

> - **THEN** the survivor count of that partition rises and the step fails naming the partition

## Why the loop cannot satisfy it

The step it names is `mutation_ceiling` of `gate-on-a-mutation-survivor-ceiling` (`verification/FR-1214`). On 2026-11-14 the owner decided that mutation testing runs in no gate (a RESHER prepush with a mutation step ran 10 h 22 min and did not finish, `MEASURED 2026-11-14`). `run-mutation-testing-on-demand-and-weekly` withdraws that change and keeps `verification/FR-020`: no step, no preset and no gate runs mutation, and no survivor row exists. Task 3.2 has no step to add a partition to, and S1's "the step fails" contradicts `FR-020`.

## Fault layer

Spec

The requirement names a mechanism another approved decision removes; no implementation of 3.2 can meet both.

## Proposed replacement

> ### Requirement: `verification/FR-1241` - the kits' sources are in the mutation focus
>
> The default `mutation: [focus:]` of a package with a kit SHALL include
> its `test_kit/` sources, so `--focus` and the weekly rotation
> (`verification/FR-1267`, `verification/FR-1268`) mutate kit code and its
> survivors reach the inbox (`verification/FR-1269`). Fault injection into
> a kit SHALL run against the kit's own suite, not a product's. No gate
> SHALL read the result (`verification/FR-020`).
>
> #### Scenario: a weakened kit body survives {#verification/FR-1241/S1}
> - **GIVEN** a package with a kit and no `focus:` of its own
> - **WHEN** a diff deletes an assertion in a law body and `mix gatehouse.mutate --focus` runs in that package
> - **THEN** a mutant of the law body is listed among the survivors, its tests are the kit's own suite, and the task exits 0

Task 3.2 then reads: write S1 first in `packages/gatehouse/test/gatehouse/mutation_kit_focus_test.exs`; then add `test_kit/**/*.ex` to the default focus of a package with a kit. Fault-injection plan: the default focus leaves out `test_kit/`. Caught-by plan: `mutation_kit_focus_test.exs` S1.

## Behavior change?

**YES**

A survivor in kit code no longer fails a gate; it is listed on request and filed weekly. A person decides.

## Blast radius

coupled
Capabilities affected: verification

## Downstream regeneration required

- [ ] contract.yaml (scenario `verification/FR-1241/S1` test path)
- [ ] specs/verification/spec.md
- [ ] tasks.md (task 3.2)
- [ ] tests for `verification/FR-1241/S1`

## Alternatives considered

- Drop `FR-1241` and task 3.2. Rejected: kit laws are code every product's verification trusts, the place a survivor costs most, and focus is cheap.
- Keep a ceiling step for kits only. Rejected: it is the gate the owner removed, and a share target over a few laws is the Goodhart case design.md of the drafting change describes.

## Decision

By: person (orchestrator under standing permission 13)
Date: 2026-11-14
Rationale: accepted as proposed; the owner withdrew every mutation gate step on 2026-11-14 ("cancel it, it is a blocker"), so kit sources reach mutation through the default focus and the weekly inbox.

Rationale: the Recommended line, applied 2026-12-01 with one adjustment: `mutation: [focus:]` (`verification/FR-1267`) is not built yet, so the kit glob joins the default `mutation: [sources:]`, which every focus must also match; the focus inherits it when it lands. Downstream edits applied in the same commit.
