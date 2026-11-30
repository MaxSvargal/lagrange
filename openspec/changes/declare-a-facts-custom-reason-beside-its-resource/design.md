## Context

The inventory (`testing/FR-1268`) counts a fact as `custom` when a kit's
`custom/1` gives it a reason. Only kits write that list today.

## Goals / Non-Goals

Goal: the declaration's owner writes the reason beside the declaration.
Non-goal: a second escape mechanism outside the DSL.

## Decisions

### 1. An entity of the `verification` section

`custom :identity, :by_code, "reason"` is a Spark entity with args
`[:kind, :name, :reason]`, the shape the scenario already shows. The
resource kit's `custom/1` maps it to `{kind, name, reason}`.

### 2. A verifier clause

`Lagrange.Resource.Verification.Verifiers.Declarations` refuses a
`custom` whose kind and name are not a fact the resource kit lists, and a
blank reason, so an escape cannot outlive its fact.

## Evidence

- `packages/lagrange_resource/test_kit/lagrange/resource/test_kit/kit.ex:116`:
  `custom/1` reads only `untested`.
- `openspec/changes/archive/2026-12-01-derive-verification-from-declarations/specs/testing/spec.md:48`:
  the scenario writes the escape as a declaration line.

## Risks / Trade-offs

- Escapes become cheap to add; `testing/FR-1272` counts them per
  declaration, and they only fall.
