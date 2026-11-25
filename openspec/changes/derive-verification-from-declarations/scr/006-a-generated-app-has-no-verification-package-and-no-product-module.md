# SCR-006: a generated app holds neither the verification package nor a product module, and the inventory does not see a missing companion

Status: accepted

Recommended: split `verification/FR-1254`: the generator writes the `verification` section, the companion and the kit `use` only into an app whose dependencies hold `lagrange_resource` and whose config names a product module, and a change of its own decides whether every generated app vendors that package. A person decides.

## Trigger

Signature: missing-input
Criterion: `verification/FR-1254/S1`, task 7.3
Iterations affected: 0 (found while reading the generator for task 7.3)
Cost to date on this criterion: $0.00

## Current text

`verification/FR-1254`:

> `mix lagrange_gen.gen.entity` SHALL write a resource with its `verification` section (outcomes per action), an examples companion with one row per outcome, the domain's boundary entry, and the kit `use` its domain needs. A fresh product with one generated entity SHALL pass `mix precommit` and `mix lagrange_test_kit.inventory` in gate mode with no `custom` escape and no edit.

Task 7.3's fault plan:

> Fault-injection plan: the generator omits the companion.
> Caught-by plan: `fresh_entity_gates_test.exs` S1 (the inventory reports uncovered outcomes).

## Why the loop cannot satisfy it

1. The `verification` section is an extension of `lagrange_resource`. `Mix.Tasks.LagrangeGen.New` vendors `lagrange_app`, `lagrange_gen`, `lagrange_test_kit` and `gatehouse` (`packages/lagrange_gen/lib/mix/tasks/lagrange_gen.new.ex:71`), and only their `lib` and `priv`; the resource kit and `Lagrange.Examples` live in `packages/lagrange_resource/test_kit/`. A generated app with no `lagrange_resource` does not compile the section.
2. A companion and the kit's laws run as the product module's tenants and actors (`Lagrange.Examples.Product`). A plain generated app scopes rows by `visitor_id` and has no tenant and no actor (`packages/lagrange_gen/lib/mix/tasks/lagrange_gen.gen.entity.ex:45`), so there is nothing to write the module over.
3. The inventory covers a fact by the kind its law names (`LagrangeTestKit` `Mix.Tasks.LagrangeTestKit.Inventory.entry/2`): the outcome property covers every `outcome`, with or without a companion, so the fault plan's inventory stays green.

## Fault layer

Spec

## Proposed replacement

`verification/FR-1254`: "In an app whose dependencies hold `lagrange_resource` and whose config names a product module, `mix lagrange_gen.gen.entity` SHALL write ...; in another app it SHALL write the resource, its test and the domain's boundary entry." The fault plan then reads "the generator omits the `verification` section; `mix lagrange_test_kit.inventory` lists the entity's actions as uncovered".

A second change decides the vendoring and the product module of a plain app.

## Behavior change?

**YES**: what a generated app depends on and carries, which the person building on it sees. No patch is prepared.

## Blast radius

coupled
Capabilities affected: verification, platform

## Downstream regeneration required

- [x] specs/verification/spec.md
- [x] tasks.md (task 7.3)
- [x] tests for `verification/FR-1254/S1`

## Alternatives considered

- Vendor `lagrange_resource` and its test kit into every generated app now. Rejected here: it changes every generated app's dependencies, lock and build time, which no approved text names.
- Write the section behind `Code.ensure_loaded?`. Rejected: a resource's extensions are a compile-time list, and a section that disappears is not a declaration.

## Decision

By: person (orchestrator under the owner's standing order; accept.sh of lane derive2d-1125)
Date: 2026-11-25
Rationale: the Recommended line. Downstream edits applied in the same commit; the vendoring and the product module of a plain app are the draft give-a-generated-app-its-verification-package.
