## Why

A note, a label, an attachment, an audit entry and a custom field all point at "some record": a customer, an invoice, a stock item. Each resource that does this writes its own pair of attributes, `owner_type` and `owner_id` in one, `subject_kind` in another, `target_type` and `target_id` in a third. Each reads the target with its own code. Two things go wrong, and both are the kind of defect a person only sees once it has already hurt:

- A reference holds a kind no resource answers to, and the screen shows a link that opens nothing.
- A reader loads the target without the tenant, so a reference written by one company opens a record of another, or the reader shows "forbidden" for one case and "missing" for another, which tells a stranger the record exists.

The first consumer, RESHER, counted on 2026-11-14: nine resources hold such a reference in two spellings (`_type` with `_id` in five, `_kind` in four), and 106 of its 160 open plans describe one. Lagrange's own `Lagrange.Operators.AuditEvent` holds `target_type` and `target_id` as plain strings with no check of the kind.

## What Changes

- A resource section `record_reference` with two entities. `reference :owner` adds `owner_type` (a string checked against the registry) and `owner_id` (a uuid, or a string where the target's key is one) and an index on the pair. `kind_reference :owner` adds only `owner_kind`, with the same check.
- A behaviour `Lagrange.Resource.Reference.Registry` that a product implements: `kinds/0` and `resource/1` (a kind to the Ash resource that answers it). The section names the registry module; the platform reads no application env.
- `Lagrange.Resource.Reference.resolve(type, id, actor:, tenant:)` reads the target through the registry's resource with the actor and tenant. A target of another tenant, a target the actor may not read, a deleted target and an unknown kind give one result, `{:error, :not_found}`.
- A write whose kind is not in the registry is refused with an error on the kind's field.

## Non-Goals

- A polymorphic Ash relationship. Ash has no relationship to a set of resources without a union per kind, and the set grows with the registry.
- Loading the target in a list. A screen that shows many references loads each kind in one read; that is the product's screen concern.
- Renaming existing attributes. The option produces the names a resource already has, so adopting it changes no column.
- A registry for the platform's own audit entries. Moving `AuditEvent` onto the option is its own change.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `tenancy`: adds `tenancy/FR-037` (a reference is declared, not hand-written), `tenancy/FR-038` (a kind is a registered kind) and `tenancy/FR-039` (a reference opens only inside its company and rights).

## Impact

- `packages/lagrange_resource`: the section, the registry behaviour, a transformer for the attributes and index, a validation for the kind, `Lagrange.Resource.Reference.resolve/3`.
- Products: a resource with no section is unchanged.

## Consumers

- RESHER: `lib/resher/extensions/label_assignment.ex` and `lib/resher/extensions/custom_info_value.ex` each hand-write an owner reference and read it with their own code; the section replaces both.
- Lagrange kernel: `packages/lagrange_kernel/lib/lagrange/operators/audit_event.ex` holds `target_type` and `target_id` as unchecked strings.

Cost: one section, one behaviour, one transformer, one validation, one function.
Escape hatch: a resource that keeps its own attributes is unchanged; the registry and `resolve/3` can be used without the section.
