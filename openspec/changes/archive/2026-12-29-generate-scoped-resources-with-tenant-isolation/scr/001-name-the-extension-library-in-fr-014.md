# SCR-001: platform/FR-014 says lagrange_app holds every SDK module generated code names, and a generated resource now names Lagrange.Resource

Status: accepted

Accepted 2026-11-24 by person (owner: apply all proposals)

Recommended: accept; reword the sentence so generated code may also name `Lagrange.Resource` from `lagrange_resource`, which the scaffold lists beside `lagrange_app`.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: contradiction
Criterion: `platform/FR-014` and `platform/FR-014/S1`
Iterations affected: 0 (found while drafting this change)
Cost to date on this criterion: $0.00

## Current text

> `lagrange_app` SHALL hold every SDK module that generated code, or a check
> the platform runs inside an application, names.

> #### Scenario: generated code names only the runtime library
> - **WHEN** an application with an entity and an operation is generated, and the SDK names in its files are collected
> - **THEN** none outside `.gatehouse.exs` is an `AxonnKit.` or `LagrangeGen.` name, and each `LagrangeApp.` name is a module `lagrange_app` defines

## Why the loop cannot satisfy it

`platform/FR-250` requires a generated organization-scoped resource to name
`Lagrange.Resource`, the extension that derives the row-level security policy
(`platform/FR-248`). That module is defined by `lagrange_resource`, not by
`lagrange_app`, so the first sentence cannot hold for it. Moving the
extension into `lagrange_app` would pull AshPostgres and the Spark
transformers into every generated application, including visitor and
account-only ones that never use it. The scenario S1 as written does not
fail (it checks only `AxonnKit.` and `LagrangeGen.` names and `LagrangeApp.`
definitions), so the contradiction is in the requirement's first sentence.

## Fault layer

Spec

The sentence states a package boundary that was true when only `lagrange_app`
carried runtime modules.

## Proposed replacement

> `lagrange_app` SHALL hold every SDK module that generated code, or a check
> the platform runs inside an application, names, except the `Lagrange.Resource`
> extension, which `lagrange_resource` holds and the generated application
> lists as a dependency (`platform/FR-251`).

Scenario S1 gains: and a `Lagrange.Resource` name is the one name outside
`LagrangeApp.` that generated files may carry.

## Behavior change?

**NO**

The system already behaves this way once `platform/FR-251` is approved; the
wording only records the exception. Without FR-250 and FR-251 the old and new
texts describe the same generated files.

## Blast radius

contained
Capabilities affected: platform

## Downstream regeneration required

- [ ] contract.yaml (no new scenario; S1 stays)
- [ ] specs/platform/spec.md (the sentence of `platform/FR-014` and S1's THEN)
- [ ] tasks.md (none)
- [ ] tests for `platform/FR-014/S1` (the collected-names test allows `Lagrange.Resource`)

## Alternatives considered

- Move the extension into `lagrange_app`: rejected, it burdens every
  generated application with AshPostgres and its transformers.
- A re-exporting `LagrangeApp` module: rejected, a Spark extension is named
  by its own module and a wrapper duplicates the DSL.
- Leave FR-014 as written: rejected, the sentence would be false for every
  organization-scoped application.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: accept as recommended; Lagrange.Resource is defined in packages/lagrange_resource on main and FR-250 names it, so this change MODIFIES platform/FR-014 with the exception and S1's THEN; no contract row (S1 has no test tag today) and no task.
