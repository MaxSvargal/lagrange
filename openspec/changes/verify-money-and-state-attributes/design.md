## Context

`Lagrange.Resource` is a Spark extension with sections and verifiers (`tenant_isolation`, `tenant_content`, `TenantKey`, `StateGuard`). A verifier that ran in the base extension would fire on every Lagrange resource, and Lagrange has integer money columns by design. So the rules go into a separate extension a product opts into.

## Decisions

- **A separate extension, opt-in.** `Lagrange.Resource.AttributeRules` is listed by the product's wrapper in `extensions:`. Alternative: a flag on `tenant_isolation`-style sections per resource. That asks every author to remember it, which is the failure the rule exists to prevent. Rejected.
- **The DSL holds the exceptions.** `allow_integer :attr, "reason"` and `allow_state :attr, "reason"` are entities of the section, so the reason is visible next to the attribute and a blank reason fails the build. The first consumer's draft put the exception in the attribute's `description`; a section entity is checked, a description is not.
- **A name rule for integers, a type rule for floats.** A float is wrong whatever its name. An integer is right for a count; only an integer named like an amount is suspect. The default suffix list is short on purpose and the product extends it.
- **Money types are listed, not assumed.** `money_types: [AshMoney.Types.Money]` says which modules count as money. The verifier does not depend on `ash_money`; a type module in the list is only compared by name to the attribute's type. A product with `:decimal` for quantities needs nothing listed.
- **A state machine is found by its extension.** The verifier checks the resource's extensions for `AshStateMachine` by module name, so `lagrange_resource` gains no runtime dependency on `ash_state_machine` (it has one in `:test` only).
- **Only a closed `one_of` list counts as state.** An attribute named `status` of free text is not a state; the rule is about a closed set that needs transitions.

## Reuse record

- `Lagrange.Resource.Verifiers.StateGuard` and `TenantKey`: the verifier shape (`Spark.Dsl.Verifier`, `DslError` with module and path).
- `Lagrange.Resource` sections: the `Spark.Dsl.Section` pattern for a section with entities and a reason.
- `AshStateMachine`: already a dependency of `lagrange_engine`, `lagrange_hosting` and `lagrange_kernel`, used there; this change reads its presence only.
- `Ash.Resource.Info.attributes/1`: the attribute list the verifiers walk.
- Considered and rejected: a gate source rule, because the declaration is where the type and name are known, and a verifier fails at compile with the resource and option named (`standards` catalogue rows may name either).

## Enforcement

The build of a resource fails with a `DslError` that names the module, the attribute and the fix. The probe resources in `packages/lagrange_resource/test/support` hold each case.

## Risks / Trade-offs

- **A false hit on an integer count named `_qty`.** The `allow_integer` entity is the answer, with a reason.
- **A product's own state type** (a string with a check). Not seen; the rule reads `one_of` only.

## Open Questions

- Should `money_types` also be read to reject a `:decimal` named `*_amount` in a product that lists a money type? The first consumer says no: quantities are `:decimal` there.
