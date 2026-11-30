# SCR-005: most Spark extensions a product writes against are tagged `tier: :internal`, so `verification/FR-1249` exempts them

Status: accepted

Recommended: read an extension as public when a non-internal DSL module (`use Spark.Dsl, default_extensions:`) names it or it is not marked `tier: :internal`; give the examples in task 6.4, since they are authored text for about 70 sections and entities. Task 6.1 as implemented holds the requirement's letter.

## Trigger

Signature: contradiction
Criterion: `verification/FR-1249/S2`, task 6.1
Iterations affected: 0 (found while implementing task 6.1)
Cost to date on this criterion: $0.00

## Current text

`verification/FR-1249`:

> Each `%Spark.Dsl.Entity{}` and `%Spark.Dsl.Section{}` of a framework
> package's public extension SHALL carry a non-empty `examples:`.

> **GIVEN** the same entity in an extension marked `@moduledoc tier: :internal`
> **THEN** it reports nothing for it

Task 6.1:

> add `examples:` to every public entity and section under `packages/` (83 today)

## Why the loop cannot satisfy it

The task's 83 counts every definition without an example. Seven extensions hold most of them and are marked `tier: :internal`: `Lagrange.Deliverables.Dsl`, `Lagrange.Engine.Executors.Model.Dsl`, `Lagrange.Engine.Flow.Dsl.Extension`, `Lagrange.Engine.Flow.Observability`, `Lagrange.Engine.Pipeline.Dsl.Extension`, `Lagrange.Product.Dsl` and `LagrangeAdminWeb.ProductAdmin.Dsl`. S2 exempts them. Nine definitions were left, and each has its example now. A product still writes `pipeline`, `flow` and `product` with no example in their docs, which is the reader the requirement serves.

## Fault layer

Spec

## Proposed replacement

Add to `verification/FR-1249`: "An extension that a DSL module without `tier: :internal` names under `default_extensions:` is public whatever its own tier."

## Behavior change?

**YES**: the step then fails on about 70 definitions until they carry examples. A person decides.

## Blast radius

coupled
Capabilities affected: verification

## Downstream regeneration required

- [x] specs/verification/spec.md
- [x] tasks.md (a task for the examples)
- [ ] the cheat sheets of `lagrange_engine`, `lagrange_kernel` and `lagrange_admin_kit`

## Alternatives considered

- Drop `tier: :internal` from the seven. Rejected here: the tier decides the public surface and the API snapshots, which another change owns.

## Decision

By: person (accept.sh of lane derive2c-1125)
Date: 2026-11-25
Rationale: option A: an extension a public DSL module names is public whatever its own tier, and its examples are task 6.4 of this change, not a change of its own, so that the requirement and the text that meets it archive together. No step fails until 6.4 lands the rule with the examples.
