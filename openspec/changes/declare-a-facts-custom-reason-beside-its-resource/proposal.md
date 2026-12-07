## Why

`testing/FR-1268/S2` writes a fact's escape as
`custom :identity, :by_code, "checked by the provider's import"`
(`openspec/changes/archive/2026-12-01-derive-verification-from-declarations/specs/testing/spec.md:48`),
but stage 1 gives a product no place to write that line. The escape list
is a kit callback, `custom/1`, and the resource kit fills it only from
`untested` actions
(`packages/lagrange_resource/test_kit/lagrange/resource/test_kit/kit.ex:116`).
A product whose identity is checked elsewhere must either edit a
framework kit or leave the fact uncovered, which fails it once it sets
`inventory: :gate`.

## What Changes

- **`custom kind, name, reason` in the `verification` section
  (`testing/FR-1543`).** A resource names a fact no law holds and why. The
  resource kit's `custom/1` returns these entries with the `untested`
  actions, so the inventory lists the fact as `custom` with its reason.
- **A verifier** refuses a `custom` naming a fact the resource lacks, and
  an empty reason.

## Non-Goals

- Escapes for facts of other extensions: their kits read their own DSL.
- The hand-lines ceiling on escapes (`testing/FR-1272`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1543` (added).

## Impact

- `lagrange_resource`: one entity in `Lagrange.Resource.Verification`,
  its verifier clause, and `Lagrange.Resource.TestKit.Kit.custom/1`.

## Consumers

- Lagrange's own resources in `packages/lagrange_kernel/lib`: identities filled by an import or a provider, which the inventory reports uncovered once the kernel runs it.
  Cost: one `custom` line per such fact.
  Escape hatch: none needed; the line is the escape.
- RESHER through its pin: its imported catalogues check identities in the import.
  Cost: as for Lagrange.
  Escape hatch: as for Lagrange.
