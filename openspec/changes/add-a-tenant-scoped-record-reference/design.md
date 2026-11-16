## Context

Lagrange resources are tenant-scoped by attribute multitenancy with `tenant_id` (`tenancy`), and `Lagrange.Resource` already derives row-level security from the declaration. A read through a resource's code interface with `actor:` and `tenant:` applies the policies and the tenant filter. A reference helper that goes through that path inherits both for free; one that reads by `Repo` does not.

## Decisions

- **Names are the product's, produced by role.** `reference :owner` yields `owner_type` and `owner_id`; `kind_reference :owner` yields `owner_kind`. The existing spellings in the first consumer and the platform match this, so no column changes. Alternative: one `kind` and `id` pair per resource. That fits one reference per resource only, and the first consumer has resources with two.
- **A registry behaviour, not config.** `Registry.kinds/0` and `resource/1` are module callbacks, and the section's `registry:` option names the module. The package reads no application env (`package_surface`), and a test can pass a registry of its own.
- **One answer for every refusal.** A target of another company, one the actor may not read and a deleted one all give `{:error, :not_found}`. Telling them apart tells a stranger that the record exists, which is the leak the tenant boundary exists to stop. The cause goes to the log with the kind and the tenant, not the id.
- **Resolve through the read action, not a new one.** The resolver calls `Ash.get/3` with `actor:` and `tenant:` on the registry's resource, so policies, soft-delete filters and the tenant filter apply as they do for any read. Alternative: a `resolve` action on every referencing resource. That puts a generated action on nine resources to do what one function does.
- **The id type follows the target.** A uuid by default; `id_type: :string` for a target keyed by a string (the audit entry's case). The index covers `(tenant, type, id)` when the resource has attribute multitenancy, so a lookup by target is one index read.
- **The kind check is a validation with a field.** It runs on create and on update of the kind, and it adds the error to the kind's attribute so a form can show it at the field.

## Reuse record

- `Lagrange.Resource` sections and transformers (`TenantContent`, `TenantFromParent`): the pattern for a section that adds attributes.
- `Lagrange.Resource.Verifiers.TenantKey`: reads the multitenancy attribute the index uses.
- Ash `Ash.get/3` with `actor:` and `tenant:`: the read.
- `Lagrange.Operators.AuditEvent`: the platform's own unchecked reference, the second consumer.
- Considered and rejected: `belongs_to` with a union type (a union per kind, growing with the registry), `Ash.Resource.Change` per resource (nine copies).

## Enforcement

A transformer adds the attributes and index; a validation refuses an unregistered kind; `resolve/3` is the only function that turns a reference into a record. A source rule can forbid a read of `_type`/`_id` pairs outside it; that belongs to the product's catalogue.

## Risks / Trade-offs

- **A kind removed from the registry while references exist.** The references stay; `resolve/3` answers `:not_found` and a screen shows them as unavailable. A migration of references is the product's.
- **The registry is called on each write.** It is a module function over a literal list; the cost is a list lookup.

## Open Questions

- Should the index be unique-free? Yes here; a unique pair is the product's identity to declare.
